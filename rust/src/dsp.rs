use std::f64::consts::PI;

pub const BAND_COUNT: usize = 10;
pub const SPECTRUM_BINS: usize = 48;
pub const ISO_FREQUENCIES_HZ: [f64; BAND_COUNT] = [
    31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
];

#[derive(Clone, Copy, Default)]
struct BiquadState {
    x1: f64,
    x2: f64,
    y1: f64,
    y2: f64,
}

#[derive(Clone, Copy)]
struct BiquadCoeffs {
    b0: f64,
    b1: f64,
    b2: f64,
    a1: f64,
    a2: f64,
}

impl Default for BiquadCoeffs {
    fn default() -> Self {
        Self { b0: 1.0, b1: 0.0, b2: 0.0, a1: 0.0, a2: 0.0 }
    }
}

impl BiquadCoeffs {
    fn peaking(sample_rate: f64, freq: f64, q: f64, gain_db: f64) -> Self {
        if gain_db.abs() < 0.01 || freq >= sample_rate * 0.49 {
            return Self::default();
        }
        let a = 10.0_f64.powf(gain_db / 40.0);
        let w0 = 2.0 * PI * freq / sample_rate;
        let cos_w0 = w0.cos();
        let alpha = w0.sin() / (2.0 * q);
        let b0 = 1.0 + alpha * a;
        let b1 = -2.0 * cos_w0;
        let b2 = 1.0 - alpha * a;
        let a0 = 1.0 + alpha / a;
        let a1 = -2.0 * cos_w0;
        let a2 = 1.0 - alpha / a;
        Self { b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0 }
    }

    fn low_shelf(sample_rate: f64, freq: f64, gain_db: f64) -> Self {
        if gain_db.abs() < 0.01 {
            return Self::default();
        }
        let a = 10.0_f64.powf(gain_db / 40.0);
        let w0 = 2.0 * PI * freq / sample_rate;
        let cos_w0 = w0.cos();
        let sin_w0 = w0.sin();
        let alpha = sin_w0 / 2.0 * ((a + 1.0 / a) * (1.0 / 0.707 - 1.0) + 2.0).sqrt();
        let two_sqrt_a_alpha = 2.0 * a.sqrt() * alpha;
        let b0 = a * ((a + 1.0) - (a - 1.0) * cos_w0 + two_sqrt_a_alpha);
        let b1 = 2.0 * a * ((a - 1.0) - (a + 1.0) * cos_w0);
        let b2 = a * ((a + 1.0) - (a - 1.0) * cos_w0 - two_sqrt_a_alpha);
        let a0 = (a + 1.0) + (a - 1.0) * cos_w0 + two_sqrt_a_alpha;
        let a1 = -2.0 * ((a - 1.0) + (a + 1.0) * cos_w0);
        let a2 = (a + 1.0) + (a - 1.0) * cos_w0 - two_sqrt_a_alpha;
        Self { b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0 }
    }

    fn high_shelf(sample_rate: f64, freq: f64, gain_db: f64) -> Self {
        if gain_db.abs() < 0.01 || freq >= sample_rate * 0.49 {
            return Self::default();
        }
        let a = 10.0_f64.powf(gain_db / 40.0);
        let w0 = 2.0 * PI * freq / sample_rate;
        let cos_w0 = w0.cos();
        let sin_w0 = w0.sin();
        let alpha = sin_w0 / 2.0 * ((a + 1.0 / a) * (1.0 / 0.707 - 1.0) + 2.0).sqrt();
        let two_sqrt_a_alpha = 2.0 * a.sqrt() * alpha;
        let b0 = a * ((a + 1.0) + (a - 1.0) * cos_w0 + two_sqrt_a_alpha);
        let b1 = -2.0 * a * ((a - 1.0) + (a + 1.0) * cos_w0);
        let b2 = a * ((a + 1.0) + (a - 1.0) * cos_w0 - two_sqrt_a_alpha);
        let a0 = (a + 1.0) - (a - 1.0) * cos_w0 + two_sqrt_a_alpha;
        let a1 = 2.0 * ((a - 1.0) - (a + 1.0) * cos_w0);
        let a2 = (a + 1.0) - (a - 1.0) * cos_w0 - two_sqrt_a_alpha;
        Self { b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0 }
    }

    fn high_pass(sample_rate: f64, freq: f64, q: f64) -> Self {
        if freq <= 1.0 || freq >= sample_rate * 0.49 {
            return Self::default();
        }
        let w0 = 2.0 * PI * freq / sample_rate;
        let cos_w0 = w0.cos();
        let alpha = w0.sin() / (2.0 * q);
        let b0 = (1.0 + cos_w0) * 0.5;
        let b1 = -(1.0 + cos_w0);
        let b2 = (1.0 + cos_w0) * 0.5;
        let a0 = 1.0 + alpha;
        let a1 = -2.0 * cos_w0;
        let a2 = 1.0 - alpha;
        Self { b0: b0 / a0, b1: b1 / a0, b2: b2 / a0, a1: a1 / a0, a2: a2 / a0 }
    }

    #[inline(always)]
    fn process(&self, s: &mut BiquadState, x: f64) -> f64 {
        let y = self.b0 * x + self.b1 * s.x1 + self.b2 * s.x2 - self.a1 * s.y1 - self.a2 * s.y2;
        s.x2 = s.x1;
        s.x1 = x;
        s.y2 = s.y1;
        s.y1 = y;
        y
    }
}

struct CombFilter {
    buf: Vec<f32>,
    idx: usize,
    lp: f32,
}

impl CombFilter {
    fn new(len: usize) -> Self {
        Self { buf: vec![0.0; len.max(1)], idx: 0, lp: 0.0 }
    }
    #[inline(always)]
    fn process(&mut self, input: f32, feedback: f32, damp: f32) -> f32 {
        let out = self.buf[self.idx];
        self.lp = out * (1.0 - damp) + self.lp * damp;
        self.buf[self.idx] = input + self.lp * feedback;
        self.idx += 1;
        if self.idx >= self.buf.len() {
            self.idx = 0;
        }
        out
    }
}

struct DelayLine {
    buf: Vec<f32>,
    idx: usize,
}

impl DelayLine {
    fn new(len: usize) -> Self {
        Self { buf: vec![0.0; len.max(2)], idx: 0 }
    }
    #[inline(always)]
    fn write_and_read(&mut self, input: f32, delay_samples: usize) -> f32 {
        let len = self.buf.len();
        let d = delay_samples.min(len - 1);
        let read_idx = (self.idx + len - d) % len;
        let out = self.buf[read_idx];
        self.buf[self.idx] = input;
        self.idx = (self.idx + 1) % len;
        out
    }
    #[inline(always)]
    fn read_frac(&self, delay_samples: f32) -> f32 {
        let len = self.buf.len();
        let d = delay_samples.clamp(0.0, (len - 2) as f32);
        let d0 = d.floor() as usize;
        let frac = d - d0 as f32;
        let i0 = (self.idx + len - d0) % len;
        let i1 = (self.idx + len - d0 - 1) % len;
        self.buf[i0] * (1.0 - frac) + self.buf[i1] * frac
    }
    #[inline(always)]
    fn push(&mut self, input: f32) {
        self.buf[self.idx] = input;
        self.idx = (self.idx + 1) % self.buf.len();
    }
}

pub struct DspPipeline {
    sample_rate: f64,
    pub master_enabled: bool,
    pub preamp_db: f32,
    pub band_gains_db: [f32; BAND_COUNT],
    pub tone_enabled: bool,
    pub bass_knob: f32,
    pub treble_knob: f32,
    pub balance_knob: f32,
    pub soundstage_enabled: bool,
    pub stereo_width: f32,
    pub virtualization: f32,   // 0..100 (echoic/angelic)
    pub limiter_enabled: bool,
    pub limiter_threshold_db: f32,
    pub limiter_ratio: f32,
    pub reverb_enabled: bool,
    pub reverb_room_size: f32, // 0..100
    pub reverb_damping: f32,   // 0..100
    pub reverb_pre_delay: f32, // 0..150 ms
    pub reverb_width: f32,     // 0..100
    pub reverb_echo_decay: f32,// 0..100
    pub reverb_mix: f32,       // 0..100
    pub rotation_3d: f32,      // 0..100 (speed)
    pub distance_3d: f32,      // 0..100 (spatial radius/depth)
    pub pitch_semitones: f32,  // -12..+12
    pub loudness: f32,         // 0..100
    pub sound_boost: bool,
    pub sound_optimize: bool,
    pub mono_enabled: bool,

    eq_coeffs: [BiquadCoeffs; BAND_COUNT],
    eq_state_l: [BiquadState; BAND_COUNT],
    eq_state_r: [BiquadState; BAND_COUNT],
    bass_coeffs: BiquadCoeffs,
    treble_coeffs: BiquadCoeffs,
    bass_state_l: BiquadState,
    bass_state_r: BiquadState,
    treble_state_l: BiquadState,
    treble_state_r: BiquadState,
    loud_low_coeffs: BiquadCoeffs,
    loud_high_coeffs: BiquadCoeffs,
    loud_low_l: BiquadState,
    loud_low_r: BiquadState,
    loud_high_l: BiquadState,
    loud_high_r: BiquadState,
    opt_hpf_coeffs: BiquadCoeffs,
    opt_mud_coeffs: BiquadCoeffs,
    opt_air_coeffs: BiquadCoeffs,
    opt_hpf_l: BiquadState,
    opt_hpf_r: BiquadState,
    opt_mud_l: BiquadState,
    opt_mud_r: BiquadState,
    opt_air_l: BiquadState,
    opt_air_r: BiquadState,
    reverb_combs_l: [CombFilter; 4],
    reverb_combs_r: [CombFilter; 4],
    reverb_predelay_l: DelayLine,
    reverb_predelay_r: DelayLine,
    echo_l: DelayLine,
    echo_r: DelayLine,
    virt_l: DelayLine,
    virt_r: DelayLine,
    virt_phase: f64,
    rot_l: DelayLine,
    rot_r: DelayLine,
    rot_phase: f64,
    pitch_buf_l: DelayLine,
    pitch_buf_r: DelayLine,
    pitch_phase: f32,
    limiter_env: f64,
    pub peak_l: f32,
    pub peak_r: f32,
    pub spectrum: [f32; SPECTRUM_BINS],
    spec_ring: [f32; 128],
    spec_pos: usize,
}

impl DspPipeline {
    pub fn new(sample_rate: u32) -> Self {
        let mut p = Self {
            sample_rate: sample_rate.max(8000) as f64,
            master_enabled: true,
            preamp_db: 0.0,
            band_gains_db: [0.0; BAND_COUNT],
            tone_enabled: true,
            bass_knob: 50.0,
            treble_knob: 50.0,
            balance_knob: 0.0,
            soundstage_enabled: true,
            stereo_width: 500.0,
            virtualization: 0.0,
            limiter_enabled: true,
            limiter_threshold_db: -1.0,
            limiter_ratio: 4.0,
            reverb_enabled: false,
            reverb_room_size: 45.0,
            reverb_damping: 40.0,
            reverb_pre_delay: 18.0,
            reverb_width: 75.0,
            reverb_echo_decay: 30.0,
            reverb_mix: 22.0,
            rotation_3d: 0.0,
            distance_3d: 55.0,
            pitch_semitones: 0.0,
            loudness: 0.0,
            sound_boost: false,
            sound_optimize: false,
            mono_enabled: false,
            eq_coeffs: [BiquadCoeffs::default(); BAND_COUNT],
            eq_state_l: [BiquadState::default(); BAND_COUNT],
            eq_state_r: [BiquadState::default(); BAND_COUNT],
            bass_coeffs: BiquadCoeffs::default(),
            treble_coeffs: BiquadCoeffs::default(),
            bass_state_l: BiquadState::default(),
            bass_state_r: BiquadState::default(),
            treble_state_l: BiquadState::default(),
            treble_state_r: BiquadState::default(),
            loud_low_coeffs: BiquadCoeffs::default(),
            loud_high_coeffs: BiquadCoeffs::default(),
            loud_low_l: BiquadState::default(),
            loud_low_r: BiquadState::default(),
            loud_high_l: BiquadState::default(),
            loud_high_r: BiquadState::default(),
            opt_hpf_coeffs: BiquadCoeffs::default(),
            opt_mud_coeffs: BiquadCoeffs::default(),
            opt_air_coeffs: BiquadCoeffs::default(),
            opt_hpf_l: BiquadState::default(),
            opt_hpf_r: BiquadState::default(),
            opt_mud_l: BiquadState::default(),
            opt_mud_r: BiquadState::default(),
            opt_air_l: BiquadState::default(),
            opt_air_r: BiquadState::default(),
            reverb_combs_l: [
                CombFilter::new(1116),
                CombFilter::new(1188),
                CombFilter::new(1277),
                CombFilter::new(1356),
            ],
            reverb_combs_r: [
                CombFilter::new(1139),
                CombFilter::new(1211),
                CombFilter::new(1300),
                CombFilter::new(1379),
            ],
            reverb_predelay_l: DelayLine::new(8192),
            reverb_predelay_r: DelayLine::new(8192),
            echo_l: DelayLine::new(16384),
            echo_r: DelayLine::new(20480),
            virt_l: DelayLine::new(4096),
            virt_r: DelayLine::new(4096),
            virt_phase: 0.0,
            rot_l: DelayLine::new(256),
            rot_r: DelayLine::new(256),
            rot_phase: 0.0,
            pitch_buf_l: DelayLine::new(4096),
            pitch_buf_r: DelayLine::new(4096),
            pitch_phase: 0.0,
            limiter_env: 1.0,
            peak_l: 0.0,
            peak_r: 0.0,
            spectrum: [0.0; SPECTRUM_BINS],
            spec_ring: [0.0; 128],
            spec_pos: 0,
        };
        p.recompute_filters();
        p
    }

    pub fn set_sample_rate(&mut self, sample_rate: u32) {
        let sr = sample_rate.max(8000) as f64;
        if (sr - self.sample_rate).abs() > 1.0 {
            self.sample_rate = sr;
            self.recompute_filters();
        }
    }

    pub fn recompute_filters(&mut self) {
        for i in 0..BAND_COUNT {
            self.eq_coeffs[i] = BiquadCoeffs::peaking(
                self.sample_rate,
                ISO_FREQUENCIES_HZ[i],
                1.41,
                self.band_gains_db[i] as f64,
            );
        }
        let bass_db = ((self.bass_knob - 50.0) / 50.0 * 9.0) as f64;
        let treble_db = ((self.treble_knob - 50.0) / 50.0 * 9.0) as f64;
        self.bass_coeffs = BiquadCoeffs::low_shelf(self.sample_rate, 100.0, bass_db);
        self.treble_coeffs = BiquadCoeffs::high_shelf(self.sample_rate, 8000.0, treble_db);

        let loud_norm = (self.loudness.clamp(0.0, 100.0) / 100.0) as f64;
        self.loud_low_coeffs = BiquadCoeffs::low_shelf(self.sample_rate, 85.0, loud_norm * 5.5);
        self.loud_high_coeffs = BiquadCoeffs::high_shelf(self.sample_rate, 10000.0, loud_norm * 4.0);

        self.opt_hpf_coeffs = BiquadCoeffs::high_pass(self.sample_rate, 28.0, 0.707);
        self.opt_mud_coeffs = BiquadCoeffs::peaking(self.sample_rate, 260.0, 1.2, -1.5);
        self.opt_air_coeffs = BiquadCoeffs::high_shelf(self.sample_rate, 9000.0, 2.0);
    }

    fn update_spectrum(&mut self) {
        // Lightweight DFT over 128-sample mono buffer into 48 log-spaced visual bins
        let n = 128.0_f32;
        for b in 0..SPECTRUM_BINS {
            let k = 1.0 + (b as f32 / SPECTRUM_BINS as f32).powf(1.6) * 52.0;
            let mut re = 0.0_f32;
            let mut im = 0.0_f32;
            let step = (2.0 * std::f32::consts::PI * k) / n;
            for i in 0..128 {
                let idx = (self.spec_pos + i) & 127;
                let s = self.spec_ring[idx];
                let ang = step * (i as f32);
                re += s * ang.cos();
                im -= s * ang.sin();
            }
            let mag = ((re * re + im * im).sqrt() / 24.0).clamp(0.0, 1.0);
            self.spectrum[b] = self.spectrum[b] * 0.72 + mag * 0.28;
        }
    }

    pub fn process_interleaved_stereo(&mut self, samples: &mut [f32]) {
        if !self.master_enabled {
            let mut max_l = 0.0_f32;
            let mut max_r = 0.0_f32;
            for frame in samples.chunks_exact(2) {
                max_l = max_l.max(frame[0].abs());
                max_r = max_r.max(frame[1].abs());
                self.spec_ring[self.spec_pos] = 0.5 * (frame[0] + frame[1]);
                self.spec_pos = (self.spec_pos + 1) & 127;
            }
            self.peak_l = max_l;
            self.peak_r = max_r;
            self.update_spectrum();
            return;
        }

        let preamp = 10.0_f64.powf(self.preamp_db as f64 / 20.0);
        let bal = (self.balance_knob.clamp(-100.0, 100.0) / 100.0) as f64;
        let gain_l = if bal > 0.0 { 1.0 - bal } else { 1.0 };
        let gain_r = if bal < 0.0 { 1.0 + bal } else { 1.0 };
        let width = if self.soundstage_enabled {
            (self.stereo_width.clamp(0.0, 1000.0) / 500.0) as f64
        } else {
            1.0
        };
        let thresh_lin = 10.0_f64.powf(self.limiter_threshold_db.clamp(-12.0, 0.0) as f64 / 20.0);
        let ratio = self.limiter_ratio.clamp(1.0, 8.0) as f64;
        let rev_fb = 0.50 + (self.reverb_room_size.clamp(0.0, 100.0) / 100.0) * 0.42;
        let rev_damp = (self.reverb_damping.clamp(0.0, 100.0) / 100.0) * 0.70;
        let rev_pre_samples = ((self.reverb_pre_delay.clamp(0.0, 150.0) / 1000.0) * self.sample_rate as f32) as usize;
        let rev_width = (self.reverb_width.clamp(0.0, 100.0) / 100.0) as f64;
        let echo_fb = (self.reverb_echo_decay.clamp(0.0, 100.0) / 100.0) * 0.62;
        let rev_mix = (self.reverb_mix.clamp(0.0, 100.0) / 100.0) * 0.60;
        let virt_amt = (self.virtualization.clamp(0.0, 100.0) / 100.0) as f64;
        let rot_amt = (self.rotation_3d.clamp(0.0, 100.0) / 100.0) as f64;
        let loud_amt = (self.loudness.clamp(0.0, 100.0) / 100.0) as f64;
        let loud_gain = 1.0 + loud_amt * 0.55;
        let pitch_st = self.pitch_semitones.clamp(-12.0, 12.0);
        let pitch_active = pitch_st.abs() > 0.05;
        let pitch_ratio = 2.0_f32.powf(pitch_st / 12.0);
        let sr_f = self.sample_rate.max(8000.0);
        let echo_tap_l = ((0.165 * sr_f) as usize).min(16380);
        let echo_tap_r = ((0.245 * sr_f) as usize).min(20470);

        let mut max_l = 0.0_f32;
        let mut max_r = 0.0_f32;

        for frame in samples.chunks_exact_mut(2) {
            let mut l = frame[0] as f64 * preamp;
            let mut r = frame[1] as f64 * preamp;

            if pitch_active {
                self.pitch_buf_l.push(l as f32);
                self.pitch_buf_r.push(r as f32);
                let win = 2048.0_f32;
                self.pitch_phase = (self.pitch_phase + (1.0 - pitch_ratio) / win).rem_euclid(1.0);
                let p1 = self.pitch_phase;
                let p2 = (p1 + 0.5).rem_euclid(1.0);
                let w1 = 0.5 - 0.5 * (2.0 * std::f32::consts::PI * p1).cos();
                let w2 = 1.0 - w1;
                let d1 = 16.0 + p1 * win;
                let d2 = 16.0 + p2 * win;
                l = (self.pitch_buf_l.read_frac(d1) * w1 + self.pitch_buf_l.read_frac(d2) * w2) as f64;
                r = (self.pitch_buf_r.read_frac(d1) * w1 + self.pitch_buf_r.read_frac(d2) * w2) as f64;
            }

            for i in 0..BAND_COUNT {
                l = self.eq_coeffs[i].process(&mut self.eq_state_l[i], l);
                r = self.eq_coeffs[i].process(&mut self.eq_state_r[i], r);
            }

            if self.sound_optimize {
                l = self.opt_hpf_coeffs.process(&mut self.opt_hpf_l, l);
                r = self.opt_hpf_coeffs.process(&mut self.opt_hpf_r, r);
                l = self.opt_mud_coeffs.process(&mut self.opt_mud_l, l);
                r = self.opt_mud_coeffs.process(&mut self.opt_mud_r, r);
                l = self.opt_air_coeffs.process(&mut self.opt_air_l, l);
                r = self.opt_air_coeffs.process(&mut self.opt_air_r, r);
            }

            if self.tone_enabled {
                l = self.bass_coeffs.process(&mut self.bass_state_l, l);
                r = self.bass_coeffs.process(&mut self.bass_state_r, r);
                l = self.treble_coeffs.process(&mut self.treble_state_l, l);
                r = self.treble_coeffs.process(&mut self.treble_state_r, r);
                l *= gain_l;
                r *= gain_r;
            }

            if loud_amt > 0.005 {
                l = self.loud_low_coeffs.process(&mut self.loud_low_l, l);
                r = self.loud_low_coeffs.process(&mut self.loud_low_r, r);
                l = self.loud_high_coeffs.process(&mut self.loud_high_l, l);
                r = self.loud_high_coeffs.process(&mut self.loud_high_r, r);
                l *= loud_gain;
                r *= loud_gain;
            }

            if (width - 1.0).abs() > 0.01 {
                let mid = 0.5 * (l + r);
                let side = 0.5 * (l - r) * width;
                l = mid + side;
                r = mid - side;
            }

            // Poweramp-style Virtualizer (M/S stereo expand + Haas decorrelated crossfeed + spatial air)
            if virt_amt > 0.005 {
                self.virt_phase += 2.0 * PI * 0.38 / sr_f;
                if self.virt_phase > 2.0 * PI {
                    self.virt_phase -= 2.0 * PI;
                }
                let mod_s = self.virt_phase.sin() as f32 * 18.0;
                self.virt_l.push(l as f32);
                self.virt_r.push(r as f32);
                let haas_l = (0.0135 * sr_f) as f32;
                let haas_r = (0.0195 * sr_f) as f32;
                let early_l = self.virt_r.read_frac(haas_l + mod_s) * 0.42 - self.virt_l.read_frac(haas_r * 1.4 - mod_s) * 0.24;
                let early_r = self.virt_l.read_frac(haas_r - mod_s) * 0.42 - self.virt_r.read_frac(haas_l * 1.4 + mod_s) * 0.24;
                let mid = 0.5 * (l + r);
                let side = 0.5 * (l - r) * (1.0 + virt_amt * 1.45);
                let out_l = mid * (1.0 + virt_amt * 0.06) + side + (early_l as f64) * virt_amt * 0.55;
                let out_r = mid * (1.0 + virt_amt * 0.06) - side + (early_r as f64) * virt_amt * 0.55;
                l = out_l;
                r = out_r;
            }

            // 6-Knob Reverb & Ping-Pong Echo
            if self.reverb_enabled && (rev_mix > 0.005 || echo_fb > 0.01) {
                let pre_l = self.reverb_predelay_l.write_and_read(l as f32, rev_pre_samples);
                let pre_r = self.reverb_predelay_r.write_and_read(r as f32, rev_pre_samples);
                let in_l = pre_l * 0.25;
                let in_r = pre_r * 0.25;
                let mut wet_l = 0.0_f32;
                let mut wet_r = 0.0_f32;
                for c in 0..4 {
                    wet_l += self.reverb_combs_l[c].process(in_l, rev_fb, rev_damp);
                    wet_r += self.reverb_combs_r[c].process(in_r, rev_fb, rev_damp);
                }
                if echo_fb > 0.01 {
                    let e_r = self.echo_r.read_frac(echo_tap_r as f32);
                    let e_l = self.echo_l.read_frac(echo_tap_l as f32);
                    self.echo_l.push(pre_l * 0.35 + e_r * echo_fb);
                    self.echo_r.push(pre_r * 0.35 + e_l * echo_fb);
                    wet_l += e_l * 0.45;
                    wet_r += e_r * 0.45;
                }
                let w_mid = 0.5 * (wet_l as f64 + wet_r as f64);
                let w_side = 0.5 * (wet_l as f64 - wet_r as f64) * (0.4 + rev_width * 1.2);
                let out_wl = w_mid + w_side;
                let out_wr = w_mid - w_side;
                l = l * (1.0 - rev_mix as f64 * 0.42) + out_wl * rev_mix as f64;
                r = r * (1.0 - rev_mix as f64 * 0.42) + out_wr * rev_mix as f64;
            }

            // 3D Surrounding Audio (Rotation Speed + Spatial Distance / Rear-Head Depth)
            if rot_amt > 0.005 {
                let dist_amt = (self.distance_3d as f64 / 100.0).clamp(0.15, 1.0);
                let speed_hz = 0.08 + rot_amt * 1.65;
                self.rot_phase += 2.0 * PI * speed_hz / sr_f;
                if self.rot_phase > 2.0 * PI {
                    self.rot_phase -= 2.0 * PI;
                }
                let pan = self.rot_phase.sin() * dist_amt;
                let depth = self.rot_phase.cos(); // +1 front, -1 behind
                self.rot_l.push(l as f32);
                self.rot_r.push(r as f32);
                let itd_max = (sr_f * (0.00035 + dist_amt * 0.00060)) as f32;
                let dl = if pan > 0.0 { (pan as f32) * itd_max } else { 0.0 };
                let dr = if pan < 0.0 { (-pan as f32) * itd_max } else { 0.0 };
                let rl = self.rot_l.read_frac(dl) as f64;
                let rr = self.rot_r.read_frac(dr) as f64;
                let g_l = 1.0 - pan.max(0.0) * (0.25 + dist_amt * 0.40);
                let g_r = 1.0 - (-pan).max(0.0) * (0.25 + dist_amt * 0.40);
                let rear_atten = 1.0 - ((1.0 - depth) * 0.5 * dist_amt * 0.22);
                let cross = (0.08 + dist_amt * 0.14) * (1.0 - depth * 0.45);
                l = (rl * g_l + rr * cross) * rear_atten;
                r = (rr * g_r + rl * cross) * rear_atten;
            }

            if self.mono_enabled {
                let m = 0.5 * (l + r);
                l = m;
                r = m;
            }

            // Clean Sound Boost (gentle upward loudness + smooth tanh soft-saturation, never clips)
            if self.sound_boost {
                let drive = 1.55_f64;
                let norm = 1.0 / drive.tanh();
                l = (l * drive).tanh() * norm * 1.12;
                r = (r * drive).tanh() * norm * 1.12;
            }

            if self.limiter_enabled || self.sound_boost {
                let eff_thresh = if self.sound_boost { thresh_lin.min(0.94) } else { thresh_lin };
                let peak = l.abs().max(r.abs());
                let target_gain = if peak > eff_thresh && peak > 1e-9 {
                    let over = peak / eff_thresh;
                    let compressed = over.powf(1.0 / ratio);
                    (eff_thresh * compressed) / peak
                } else {
                    1.0
                };
                let coeff = if target_gain < self.limiter_env { 0.10 } else { 0.002 };
                self.limiter_env += coeff * (target_gain - self.limiter_env);
                l *= self.limiter_env;
                r *= self.limiter_env;
            }

            let out_l = l.clamp(-1.0, 1.0) as f32;
            let out_r = r.clamp(-1.0, 1.0) as f32;
            frame[0] = out_l;
            frame[1] = out_r;
            max_l = max_l.max(out_l.abs());
            max_r = max_r.max(out_r.abs());

            self.spec_ring[self.spec_pos] = 0.5 * (out_l + out_r);
            self.spec_pos = (self.spec_pos + 1) & 127;
        }

        self.peak_l = max_l;
        self.peak_r = max_r;
        self.update_spectrum();
    }
}
