use std::collections::VecDeque;
use std::fs::File;
use std::sync::atomic::{AtomicBool, AtomicI64, AtomicU32, Ordering};
use std::sync::Arc;
use std::thread;
use std::time::Duration;

use oboe::{
    AudioOutputCallback, AudioOutputStreamSafe, AudioStream, AudioStreamAsync, AudioStreamBuilder,
    DataCallbackResult, Output, PerformanceMode, SharingMode, Stereo,
};
use parking_lot::Mutex;
use symphonia::core::audio::{AudioBufferRef, Signal};
use symphonia::core::codecs::DecoderOptions;
use symphonia::core::formats::{FormatOptions, SeekMode, SeekTo};
use symphonia::core::io::MediaSourceStream;
use symphonia::core::meta::MetadataOptions;
use symphonia::core::probe::Hint;
use symphonia::core::units::Time;

use crate::dsp::DspPipeline;

const RING_CAPACITY_SAMPLES: usize = 48000 * 2 * 2; // 2 seconds stereo @ 48kHz

enum PlayerCmd {
    Play(String),
    SeekMs(u64),
    Stop,
}

pub struct SharedAudioState {
    pub ring: Mutex<VecDeque<f32>>,
    pub dsp: Mutex<DspPipeline>,
    pub current_file: Mutex<Option<String>>,
    pub next_file: Mutex<Option<String>>,
    pub is_playing: AtomicBool,
    pub position_ms: AtomicI64,
    pub duration_ms: AtomicI64,
    pub sample_rate: AtomicU32,
    pub channels: AtomicU32,
    pub bits_per_sample: AtomicU32,
    pub tempo: Mutex<f32>,
    pub crossfade_ms: AtomicU32,
    pub buffer_ms: AtomicU32,
    pub decoded_frames: AtomicI64,
    pub track_ended: AtomicBool,
    pub gapless_advanced: AtomicBool,
}

impl SharedAudioState {
    pub fn new() -> Self {
        Self {
            ring: Mutex::new(VecDeque::with_capacity(RING_CAPACITY_SAMPLES)),
            dsp: Mutex::new(DspPipeline::new(48000)),
            current_file: Mutex::new(None),
            next_file: Mutex::new(None),
            is_playing: AtomicBool::new(false),
            position_ms: AtomicI64::new(0),
            duration_ms: AtomicI64::new(0),
            sample_rate: AtomicU32::new(48000),
            channels: AtomicU32::new(2),
            bits_per_sample: AtomicU32::new(24),
            tempo: Mutex::new(1.0),
            crossfade_ms: AtomicU32::new(0),
            buffer_ms: AtomicU32::new(40),
            decoded_frames: AtomicI64::new(0),
            track_ended: AtomicBool::new(false),
            gapless_advanced: AtomicBool::new(false),
        }
    }
}

struct OboeCallback {
    shared: Arc<SharedAudioState>,
    scratch: Vec<f32>,
}

impl AudioOutputCallback for OboeCallback {
    type FrameType = (f32, Stereo);

    fn on_audio_ready(
        &mut self,
        _stream: &mut dyn AudioOutputStreamSafe,
        audio_data: &mut [(f32, f32)],
    ) -> DataCallbackResult {
        let needed_samples = audio_data.len() * 2;
        if self.scratch.len() < needed_samples {
            self.scratch.resize(needed_samples, 0.0);
        }

        let buf = &mut self.scratch[..needed_samples];
        if !self.shared.is_playing.load(Ordering::Relaxed) {
            buf.fill(0.0);
        } else {
            let mut ring = self.shared.ring.lock();
            let avail = ring.len().min(needed_samples);
            for i in 0..avail {
                buf[i] = ring.pop_front().unwrap_or(0.0);
            }
            if avail < needed_samples {
                buf[avail..].fill(0.0);
            }
        }

        {
            let mut dsp = self.shared.dsp.lock();
            dsp.process_interleaved_stereo(buf);
        }

        for (i, frame) in audio_data.iter_mut().enumerate() {
            frame.0 = buf[i * 2];
            frame.1 = buf[i * 2 + 1];
        }

        DataCallbackResult::Continue
    }
}

pub struct AudioPlayer {
    pub shared: Arc<SharedAudioState>,
    cmd_tx: Mutex<Option<std::sync::mpsc::Sender<PlayerCmd>>>,
    stream: Mutex<Option<AudioStreamAsync<Output, OboeCallback>>>,
}

impl AudioPlayer {
    pub fn new() -> Self {
        let shared = Arc::new(SharedAudioState::new());
        let (tx, rx) = std::sync::mpsc::channel::<PlayerCmd>();

        let player = Self {
            shared: Arc::clone(&shared),
            cmd_tx: Mutex::new(Some(tx)),
            stream: Mutex::new(None),
        };

        let decoder_shared = Arc::clone(&shared);
        thread::Builder::new()
            .name("sw_decoder".into())
            .spawn(move || decoder_loop(decoder_shared, rx))
            .ok();

        player
    }

    fn ensure_stream(&self, sample_rate: u32) {
        let mut guard = self.stream.lock();
        let current_sr = self.shared.sample_rate.load(Ordering::Relaxed);
        if guard.is_some() && current_sr == sample_rate {
            return;
        }
        if let Some(mut old) = guard.take() {
            let _ = old.stop();
        }

        self.shared.sample_rate.store(sample_rate, Ordering::Relaxed);
        self.shared.dsp.lock().set_sample_rate(sample_rate);

        let cb = OboeCallback {
            shared: Arc::clone(&self.shared),
            scratch: vec![0.0; 4096],
        };

        let result = AudioStreamBuilder::default()
            .set_performance_mode(PerformanceMode::LowLatency)
            .set_sharing_mode(SharingMode::Shared)
            .set_sample_rate(sample_rate as i32)
            .set_channel_count::<Stereo>()
            .set_format::<f32>()
            .set_callback(cb)
            .open_stream();

        if let Ok(mut stream) = result {
            let _ = stream.start();
            *guard = Some(stream);
        } else {
            log::error!("Failed to open Oboe audio stream at {} Hz", sample_rate);
        }
    }

    pub fn play_file(&self, path: String) {
        *self.shared.current_file.lock() = Some(path.clone());
        self.shared.track_ended.store(false, Ordering::Relaxed);
        self.shared.is_playing.store(true, Ordering::Relaxed);
        if let Some(tx) = self.cmd_tx.lock().as_ref() {
            let _ = tx.send(PlayerCmd::Play(path));
        }
    }

    pub fn set_next_file(&self, path: Option<String>) {
        *self.shared.next_file.lock() = path;
    }

    pub fn pause(&self) {
        self.shared.is_playing.store(false, Ordering::Relaxed);
    }

    pub fn resume(&self) {
        self.shared.is_playing.store(true, Ordering::Relaxed);
    }

    pub fn stop(&self) {
        self.shared.is_playing.store(false, Ordering::Relaxed);
        *self.shared.current_file.lock() = None;
        if let Some(tx) = self.cmd_tx.lock().as_ref() {
            let _ = tx.send(PlayerCmd::Stop);
        }
        self.shared.ring.lock().clear();
        self.shared.position_ms.store(0, Ordering::Relaxed);
    }

    pub fn seek_ms(&self, ms: u64) {
        if let Some(tx) = self.cmd_tx.lock().as_ref() {
            let _ = tx.send(PlayerCmd::SeekMs(ms));
        }
    }

    pub fn sync_sample_rate(&self, sr: u32) {
        self.ensure_stream(sr);
    }
}

pub fn compute_waveform_bars(path: &str, count: usize) -> Vec<f32> {
    let mut bars = vec![0.18_f32; count.max(1)];
    let Some((mut fmt, mut dec, tid, _sr, _dur)) = open_track(path) else {
        return bars;
    };
    let mut peaks = Vec::with_capacity(2048);
    let mut step_counter = 0usize;
    let mut tmp = Vec::with_capacity(4096);
    while let Ok(packet) = fmt.next_packet() {
        if packet.track_id() != tid {
            continue;
        }
        if let Ok(decoded) = dec.decode(&packet) {
            push_audio_buf(&decoded, &mut tmp);
            let mut max_v = 0.0_f32;
            for &s in &tmp {
                max_v = max_v.max(s.abs());
            }
            peaks.push(max_v);
            step_counter += 1;
            if step_counter > 6000 {
                break;
            }
        }
    }
    if peaks.is_empty() {
        return bars;
    }
    for (i, bar) in bars.iter_mut().enumerate() {
        let start = (i * peaks.len()) / count;
        let end = (((i + 1) * peaks.len()) / count).max(start + 1).min(peaks.len());
        let mut sum = 0.0_f32;
        for &p in &peaks[start..end] {
            sum += p;
        }
        let avg = sum / ((end - start) as f32);
        *bar = (avg * 1.35).clamp(0.10, 1.0);
    }
    bars
}

fn push_audio_buf(buf: &AudioBufferRef<'_>, out: &mut Vec<f32>) {
    out.clear();
    let channels = buf.spec().channels.count();
    let frames = buf.frames();
    match buf {
        AudioBufferRef::F32(b) => {
            for f in 0..frames {
                let l = b.chan(0)[f];
                let r = if channels > 1 { b.chan(1)[f] } else { l };
                out.push(l);
                out.push(r);
            }
        }
        AudioBufferRef::S16(b) => {
            let scale = 1.0 / 32768.0;
            for f in 0..frames {
                let l = b.chan(0)[f] as f32 * scale;
                let r = if channels > 1 { b.chan(1)[f] as f32 * scale } else { l };
                out.push(l);
                out.push(r);
            }
        }
        AudioBufferRef::S32(b) => {
            let scale = 1.0 / 2147483648.0;
            for f in 0..frames {
                let l = b.chan(0)[f] as f32 * scale;
                let r = if channels > 1 { b.chan(1)[f] as f32 * scale } else { l };
                out.push(l);
                out.push(r);
            }
        }
        AudioBufferRef::U8(b) => {
            for f in 0..frames {
                let l = (b.chan(0)[f] as f32 - 128.0) / 128.0;
                let r = if channels > 1 { (b.chan(1)[f] as f32 - 128.0) / 128.0 } else { l };
                out.push(l);
                out.push(r);
            }
        }
        AudioBufferRef::S24(b) => {
            let scale = 1.0 / 8388608.0;
            for f in 0..frames {
                let l = b.chan(0)[f].inner() as f32 * scale;
                let r = if channels > 1 { b.chan(1)[f].inner() as f32 * scale } else { l };
                out.push(l);
                out.push(r);
            }
        }
        _ => {}
    }
}

fn open_track(
    path: &str,
) -> Option<(
    Box<dyn symphonia::core::formats::FormatReader>,
    Box<dyn symphonia::core::codecs::Decoder>,
    u32,
    u32,
    i64,
)> {
    let file = File::open(path).ok()?;
    let mss = MediaSourceStream::new(Box::new(file), Default::default());
    let mut hint = Hint::new();
    if let Some(ext) = std::path::Path::new(path).extension().and_then(|e| e.to_str()) {
        hint.with_extension(ext);
    }

    let probed = symphonia::default::get_probe()
        .format(&hint, mss, &FormatOptions::default(), &MetadataOptions::default())
        .ok()?;
    let format = probed.format;
    let track = format.default_track()?;
    let track_id = track.id;
    let sr = track.codec_params.sample_rate.unwrap_or(48000);
    let ch = track.codec_params.channels.map(|c| c.count() as u32).unwrap_or(2);
    let bps = track.codec_params.bits_per_sample.unwrap_or(16);
    crate::PLAYER.shared.channels.store(ch, Ordering::Relaxed);
    crate::PLAYER.shared.bits_per_sample.store(bps, Ordering::Relaxed);
    let duration_ms = track
        .codec_params
        .n_frames
        .map(|n| ((n as u128 * 1000) / sr.max(1) as u128) as i64)
        .unwrap_or(0);

    let decoder = symphonia::default::get_codecs()
        .make(&track.codec_params, &DecoderOptions::default())
        .ok()?;
    Some((format, decoder, track_id, sr, duration_ms))
}

fn decoder_loop(shared: Arc<SharedAudioState>, rx: std::sync::mpsc::Receiver<PlayerCmd>) {
    let mut current: Option<(
        Box<dyn symphonia::core::formats::FormatReader>,
        Box<dyn symphonia::core::codecs::Decoder>,
        u32,
        u32,
    )> = None;
    let mut interleaved = Vec::with_capacity(8192);

    loop {
        while let Ok(cmd) = rx.try_recv() {
            match cmd {
                PlayerCmd::Play(path) => {
                    shared.ring.lock().clear();
                    shared.decoded_frames.store(0, Ordering::Relaxed);
                    shared.position_ms.store(0, Ordering::Relaxed);
                    shared.track_ended.store(false, Ordering::Relaxed);
                    shared.gapless_advanced.store(false, Ordering::Relaxed);
                    if let Some((fmt, dec, tid, sr, dur)) = open_track(&path) {
                        shared.duration_ms.store(dur, Ordering::Relaxed);
                        crate::PLAYER.sync_sample_rate(sr);
                        current = Some((fmt, dec, tid, sr));
                    } else {
                        log::error!("Failed to open audio file: {}", path);
                        current = None;
                    }
                }
                PlayerCmd::SeekMs(ms) => {
                    if let Some((fmt, dec, tid, sr)) = current.as_mut() {
                        shared.ring.lock().clear();
                        let secs = ms / 1000;
                        let frac = ((ms % 1000) as f64) / 1000.0;
                        let _ = fmt.seek(
                            SeekMode::Accurate,
                            SeekTo::Time {
                                time: Time::new(secs, frac),
                                track_id: Some(*tid),
                            },
                        );
                        dec.reset();
                        let frames = (ms as u128 * (*sr as u128)) / 1000;
                        shared.decoded_frames.store(frames as i64, Ordering::Relaxed);
                        shared.position_ms.store(ms as i64, Ordering::Relaxed);
                    }
                }
                PlayerCmd::Stop => {
                    current = None;
                    shared.ring.lock().clear();
                }
            }
        }

        let Some((fmt, dec, tid, sr)) = current.as_mut() else {
            thread::sleep(Duration::from_millis(20));
            continue;
        };

        if shared.ring.lock().len() > RING_CAPACITY_SAMPLES / 2 {
            thread::sleep(Duration::from_millis(10));
            continue;
        }

        match fmt.next_packet() {
            Ok(packet) => {
                if packet.track_id() != *tid {
                    continue;
                }
                if let Ok(decoded) = dec.decode(&packet) {
                    push_audio_buf(&decoded, &mut interleaved);
                    let frames_added = (interleaved.len() / 2) as i64;
                    let tempo = (*shared.tempo.lock()).clamp(0.5, 2.0);
                    {
                        let mut ring = shared.ring.lock();
                        if (tempo - 1.0).abs() < 0.01 {
                            ring.extend(interleaved.iter().copied());
                        } else if frames_added > 1 {
                            let out_frames = ((frames_added as f32) / tempo).max(1.0) as usize;
                            for i in 0..out_frames {
                                let src_pos = (i as f32 * tempo).min((frames_added - 1) as f32);
                                let idx = src_pos as usize;
                                let frac = src_pos - (idx as f32);
                                let next_idx = (idx + 1).min((frames_added - 1) as usize);
                                let l = interleaved[idx * 2] * (1.0 - frac) + interleaved[next_idx * 2] * frac;
                                let r = interleaved[idx * 2 + 1] * (1.0 - frac) + interleaved[next_idx * 2 + 1] * frac;
                                ring.push_back(l);
                                ring.push_back(r);
                            }
                        }
                    }
                    let total_frames = shared.decoded_frames.fetch_add(frames_added, Ordering::Relaxed) + frames_added;
                    let ring_frames = ((shared.ring.lock().len() / 2) as f32 * tempo) as i64;
                    let played_frames = (total_frames - ring_frames).max(0);
                    let pos_ms = (played_frames * 1000) / (*sr as i64).max(1);
                    shared.position_ms.store(pos_ms, Ordering::Relaxed);
                }
            }
            Err(_) => {
                // Gapless transition if next_file is queued
                let next = shared.next_file.lock().take();
                if let Some(next_path) = next {
                    let xfade_ms = shared.crossfade_ms.load(Ordering::Relaxed);
                    if xfade_ms > 0 {
                        let mut ring = shared.ring.lock();
                        let sr_val = (*sr as usize).max(1);
                        let fade_samples = ((xfade_ms as usize * sr_val) / 1000) * 2;
                        let len = ring.len();
                        let apply = fade_samples.min(len);
                        if apply > 0 {
                            let start = len - apply;
                            for (idx, s) in ring.iter_mut().skip(start).enumerate() {
                                let g = 1.0 - (idx as f32 / apply as f32);
                                *s *= g;
                            }
                        }
                    }
                    shared.decoded_frames.store(0, Ordering::Relaxed);
                    shared.position_ms.store(0, Ordering::Relaxed);
                    if let Some((nfmt, ndec, ntid, nsr, ndur)) = open_track(&next_path) {
                        *shared.current_file.lock() = Some(next_path);
                        shared.duration_ms.store(ndur, Ordering::Relaxed);
                        crate::PLAYER.sync_sample_rate(nsr);
                        shared.gapless_advanced.store(true, Ordering::Relaxed);
                        current = Some((nfmt, ndec, ntid, nsr));
                        continue;
                    }
                }
                shared.track_ended.store(true, Ordering::Relaxed);
                current = None;
            }
        }
    }
}
