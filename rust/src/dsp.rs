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
    pub limiter_enabled: bool,
    pub limiter_threshold_db: f32,
    pub limiter_ratio: f32,
    pub reverb_enabled: bool,
    pub reverb_room_size: f32, // 0..100
    pub reverb_damping: f32,   // 0..100
    pub reverb_mix: f32,       // 0..100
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
    reverb_combs_l: [CombFilter; 4],
    reverb_combs_r: [CombFilter; 4],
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
            limiter_enabled: true,
            limiter_threshold_db: -1.0,
            limiter_ratio: 4.0,
            reverb_enabled: false,
            reverb_room_size: 45.0,
            reverb_damping: 40.0,
            reverb_mix: 22.0,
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
        let rev_fb = 0.55 + (self.reverb_room_size.clamp(0.0, 100.0) / 100.0) * 0.36;
        let rev_damp = (self.reverb_damping.clamp(0.0, 100.0) / 100.0) * 0.65;
        let rev_mix = (self.reverb_mix.clamp(0.0, 100.0) / 100.0) * 0.55;

        let mut max_l = 0.0_f32;
        let mut max_r = 0.0_f32;

        for frame in samples.chunks_exact_mut(2) {
            let mut l = frame[0] as f64 * preamp;
            let mut r = frame[1] as f64 * preamp;

            for i in 0..BAND_COUNT {
                l = self.eq_coeffs[i].process(&mut self.eq_state_l[i], l);
                r = self.eq_coeffs[i].process(&mut self.eq_state_r[i], r);
            }

            if self.tone_enabled {
                l = self.bass_coeffs.process(&mut self.bass_state_l, l);
                r = self.bass_coeffs.process(&mut self.bass_state_r, r);
                l = self.treble_coeffs.process(&mut self.treble_state_l, l);
                r = self.treble_coeffs.process(&mut self.treble_state_r, r);
                l *= gain_l;
                r *= gain_r;
            }

            if (width - 1.0).abs() > 0.01 {
                let mid = 0.5 * (l + r);
                let side = 0.5 * (l - r) * width;
                l = mid + side;
                r = mid - side;
            }

            if self.reverb_enabled && rev_mix > 0.005 {
                let in_l = l as f32 * 0.25;
                let in_r = r as f32 * 0.25;
                let mut wet_l = 0.0_f32;
                let mut wet_r = 0.0_f32;
                for c in 0..4 {
                    wet_l += self.reverb_combs_l[c].process(in_l, rev_fb, rev_damp);
                    wet_r += self.reverb_combs_r[c].process(in_r, rev_fb, rev_damp);
                }
                l = l * (1.0 - rev_mix as f64 * 0.4) + (wet_l as f64) * rev_mix as f64;
                r = r * (1.0 - rev_mix as f64 * 0.4) + (wet_r as f64) * rev_mix as f64;
            }

            if self.mono_enabled {
                let m = 0.5 * (l + r);
                l = m;
                r = m;
            }

            if self.limiter_enabled {
                let peak = l.abs().max(r.abs());
                let target_gain = if peak > thresh_lin && peak > 1e-9 {
                    let over = peak / thresh_lin;
                    let compressed = over.powf(1.0 / ratio);
                    (thresh_lin * compressed) / peak
                } else {
                    1.0
                };
                let coeff = if target_gain < self.limiter_env { 0.08 } else { 0.002 };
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
