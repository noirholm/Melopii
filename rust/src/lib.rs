mod dsp;
mod player;

use std::ffi::CStr;
use std::os::raw::c_char;
use std::sync::atomic::Ordering;

use once_cell::sync::Lazy;
use player::AudioPlayer;

pub static PLAYER: Lazy<AudioPlayer> = Lazy::new(|| {
    android_logger::init_once(
        android_logger::Config::default()
            .with_max_level(log::LevelFilter::Info)
            .with_tag("Melopii_Nholm"),
    );
    AudioPlayer::new()
});

#[no_mangle]
pub extern "C" fn sw_init() {
    Lazy::force(&PLAYER);
}

#[no_mangle]
pub extern "C" fn sw_play_file(path_ptr: *const c_char) {
    if path_ptr.is_null() {
        return;
    }
    let c_str = unsafe { CStr::from_ptr(path_ptr) };
    if let Ok(path) = c_str.to_str() {
        PLAYER.play_file(path.to_string());
    }
}

#[no_mangle]
pub extern "C" fn sw_set_next_file(path_ptr: *const c_char) {
    if path_ptr.is_null() {
        PLAYER.set_next_file(None);
        return;
    }
    let c_str = unsafe { CStr::from_ptr(path_ptr) };
    if let Ok(path) = c_str.to_str() {
        PLAYER.set_next_file(Some(path.to_string()));
    }
}

#[no_mangle]
pub extern "C" fn sw_pause() {
    PLAYER.pause();
}

#[no_mangle]
pub extern "C" fn sw_resume() {
    PLAYER.resume();
}

#[no_mangle]
pub extern "C" fn sw_stop() {
    PLAYER.stop();
}

#[no_mangle]
pub extern "C" fn sw_seek_ms(ms: u64) {
    PLAYER.seek_ms(ms);
}

#[no_mangle]
pub extern "C" fn sw_set_master_enabled(enabled: bool) {
    PLAYER.shared.dsp.lock().master_enabled = enabled;
}

#[no_mangle]
pub extern "C" fn sw_set_preamp(db: f32) {
    PLAYER.shared.dsp.lock().preamp_db = db.clamp(-15.0, 15.0);
}

#[no_mangle]
pub extern "C" fn sw_set_eq_band(band: u32, gain_db: f32) {
    let idx = band as usize;
    if idx < dsp::BAND_COUNT {
        let mut dsp = PLAYER.shared.dsp.lock();
        dsp.band_gains_db[idx] = gain_db.clamp(-15.0, 15.0);
        dsp.recompute_filters();
    }
}

#[no_mangle]
pub extern "C" fn sw_set_tone(bass: f32, treble: f32, balance: f32, enabled: bool) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.bass_knob = bass.clamp(0.0, 100.0);
    dsp.treble_knob = treble.clamp(0.0, 100.0);
    dsp.balance_knob = balance.clamp(-100.0, 100.0);
    dsp.tone_enabled = enabled;
    dsp.recompute_filters();
}

#[no_mangle]
pub extern "C" fn sw_set_soundstage(width: f32, enabled: bool) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.stereo_width = width.clamp(0.0, 1000.0);
    dsp.soundstage_enabled = enabled;
}

#[no_mangle]
pub extern "C" fn sw_set_limiter(threshold_db: f32, ratio: f32, enabled: bool) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.limiter_threshold_db = threshold_db.clamp(-12.0, 0.0);
    dsp.limiter_ratio = ratio.clamp(1.0, 8.0);
    dsp.limiter_enabled = enabled;
}

#[no_mangle]
pub extern "C" fn sw_get_position_ms() -> i64 {
    PLAYER.shared.position_ms.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_get_duration_ms() -> i64 {
    PLAYER.shared.duration_ms.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_get_sample_rate() -> u32 {
    PLAYER.shared.sample_rate.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_is_playing() -> bool {
    PLAYER.shared.is_playing.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_has_track_ended() -> bool {
    PLAYER.shared.track_ended.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_get_peaks(out_l: *mut f32, out_r: *mut f32) {
    let dsp = PLAYER.shared.dsp.lock();
    if !out_l.is_null() {
        unsafe { *out_l = dsp.peak_l };
    }
    if !out_r.is_null() {
        unsafe { *out_r = dsp.peak_r };
    }
}

#[no_mangle]
pub extern "C" fn sw_set_reverb(room_size: f32, damping: f32, mix: f32, enabled: bool) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.reverb_room_size = room_size.clamp(0.0, 100.0);
    dsp.reverb_damping = damping.clamp(0.0, 100.0);
    dsp.reverb_mix = mix.clamp(0.0, 100.0);
    dsp.reverb_enabled = enabled;
}

#[no_mangle]
pub extern "C" fn sw_set_reverb_full(
    room_size: f32,
    damping: f32,
    pre_delay: f32,
    width: f32,
    echo_decay: f32,
    mix: f32,
    enabled: bool,
) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.reverb_room_size = room_size.clamp(0.0, 100.0);
    dsp.reverb_damping = damping.clamp(0.0, 100.0);
    dsp.reverb_pre_delay = pre_delay.clamp(0.0, 150.0);
    dsp.reverb_width = width.clamp(0.0, 100.0);
    dsp.reverb_echo_decay = echo_decay.clamp(0.0, 100.0);
    dsp.reverb_mix = mix.clamp(0.0, 100.0);
    dsp.reverb_enabled = enabled;
}

#[no_mangle]
pub extern "C" fn sw_set_virtualization(amount: f32) {
    PLAYER.shared.dsp.lock().virtualization = amount.clamp(0.0, 100.0);
}

#[no_mangle]
pub extern "C" fn sw_set_advanced_fx(rotation_3d: f32, pitch_semitones: f32, loudness: f32) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.rotation_3d = rotation_3d.clamp(0.0, 100.0);
    dsp.pitch_semitones = pitch_semitones.clamp(-12.0, 12.0);
    dsp.loudness = loudness.clamp(0.0, 100.0);
    dsp.recompute_filters();
}

#[no_mangle]
pub extern "C" fn sw_set_3d_audio(rotation_speed: f32, distance: f32) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.rotation_3d = rotation_speed.clamp(0.0, 100.0);
    dsp.distance_3d = distance.clamp(0.0, 100.0);
}

#[no_mangle]
pub extern "C" fn sw_set_sound_modes(sound_boost: bool, sound_optimize: bool) {
    let mut dsp = PLAYER.shared.dsp.lock();
    dsp.sound_boost = sound_boost;
    dsp.sound_optimize = sound_optimize;
}

#[no_mangle]
pub extern "C" fn sw_get_spectrum(out_bins: *mut f32, count: u32) {
    if out_bins.is_null() || count == 0 {
        return;
    }
    let dsp = PLAYER.shared.dsp.lock();
    let n = (count as usize).min(dsp::SPECTRUM_BINS);
    unsafe {
        std::ptr::copy_nonoverlapping(dsp.spectrum.as_ptr(), out_bins, n);
    }
}

#[no_mangle]
pub extern "C" fn sw_set_mono(enabled: bool) {
    PLAYER.shared.dsp.lock().mono_enabled = enabled;
}

#[no_mangle]
pub extern "C" fn sw_set_tempo(tempo: f32) {
    *PLAYER.shared.tempo.lock() = tempo.clamp(0.5, 2.0);
}

#[no_mangle]
pub extern "C" fn sw_set_crossfade_ms(ms: u32) {
    PLAYER.shared.crossfade_ms.store(ms.min(10000), Ordering::Relaxed);
}

#[no_mangle]
pub extern "C" fn sw_set_buffer_ms(ms: u32) {
    PLAYER.shared.buffer_ms.store(ms.clamp(10, 200), Ordering::Relaxed);
}

#[no_mangle]
pub extern "C" fn sw_consume_gapless_advanced() -> bool {
    PLAYER.shared.gapless_advanced.swap(false, Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_get_channels() -> u32 {
    PLAYER.shared.channels.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_get_bits_per_sample() -> u32 {
    PLAYER.shared.bits_per_sample.load(Ordering::Relaxed)
}

#[no_mangle]
pub extern "C" fn sw_get_current_file(out_buf: *mut u8, max_len: u32) -> i32 {
    if out_buf.is_null() || max_len == 0 {
        return 0;
    }
    let guard = PLAYER.shared.current_file.lock();
    let Some(ref path) = *guard else {
        return 0;
    };
    let bytes = path.as_bytes();
    let n = bytes.len().min((max_len as usize).saturating_sub(1));
    unsafe {
        std::ptr::copy_nonoverlapping(bytes.as_ptr(), out_buf, n);
        *out_buf.add(n) = 0;
    }
    n as i32
}

#[no_mangle]
pub extern "C" fn sw_compute_waveform(path_ptr: *const c_char, out_bars: *mut f32, count: u32) {
    if path_ptr.is_null() || out_bars.is_null() || count == 0 {
        return;
    }
    let c_str = unsafe { CStr::from_ptr(path_ptr) };
    if let Ok(path) = c_str.to_str() {
        let bars = player::compute_waveform_bars(path, count as usize);
        let n = bars.len().min(count as usize);
        unsafe {
            std::ptr::copy_nonoverlapping(bars.as_ptr(), out_bars, n);
        }
    }
}
