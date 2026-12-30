//! Face sign-in, the camera and model side of bxos-face (MatchBox Native Fusion, native builds only).
//!
//! The policy (templates, thresholds, liveness rule, lockouts, who may ask) stays in BoxLang (bxface.*); this file only takes
//! pictures and turns them into numbers:
//!
//! faceCamera(emitter)                         { present, name, device, ir, emitter }: the camera bxos-face would use
//! faceCapture(models, emitter, timeoutMs)     one IR light on/off pair: { face, score, on, off, embedding[128], ms, error }
//! faceRelease()                               closes the camera and turns the IR light off
//! faceFetch(url, dest, sha256)                downloads with curl to dest.part, checks the SHA-256, renames: { ok, size, error }
//! faceSha256(path)                            the SHA-256 of a file as hex, "" when it cannot be read
//! faceWriteSecret(path, text)                 writes a file 0600 (its folder 0700), atomically
//! faceNow()                                   seconds since 1970
//!
//! The camera is BXOS_FACE_FRAMES (a folder of NNN-on.png / NNN-off.png pairs, used in a loop) or a V4L2 device. The IR light is
//! switched through the camera's UVC extension unit, as the emitter config says (BXOS_FACE_EMITTER, JSON: device, unit, selector,
//! on, off). Without a config there is no off frame (`off` is -1) and BoxLang fails liveness closed.
use image::{imageops::FilterType, GrayImage, RgbImage};
use matchbox_vm::types::{BxNativeFunction, BxVM, BxValue};
use ndarray::Array4;
use ort::{session::Session, value::Tensor};
use sha2::{Digest, Sha256};
use std::cell::RefCell;
use std::collections::HashMap;
use std::ffi::CString;
use std::io::{Error, Read, Write};
use std::os::raw::{c_int, c_ulong, c_void};
use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

const DETECTOR: &str = "face_detection_yunet_2023mar.onnx";
const RECOGNIZER: &str = "face_recognition_sface_2021dec.onnx";
/// The 112 x 112 landmark positions SFace was trained on (eyes, nose tip, mouth corners).
const ALIGNED: [[f32; 2]; 5] = [[38.2946, 51.6963], [73.5318, 51.5014], [56.0252, 71.7366], [41.5493, 92.3655], [70.7299, 92.2041]];
const MIN_DETECTION: f32 = 0.6;

// ---------------------------------------------------------------------------------------------------------------- VM helpers

fn text(vm: &mut dyn BxVM, args: &[BxValue], i: usize) -> String {
    args.get(i).filter(|v| !v.is_null()).map(|v| vm.to_string(*v)).unwrap_or_default()
}

fn number(vm: &mut dyn BxVM, args: &[BxValue], i: usize, fallback: f64) -> f64 {
    match args.get(i).filter(|v| !v.is_null()) {
        Some(v) => {
            let n = v.as_number();
            if n.is_nan() { vm.to_string(*v).trim().parse().unwrap_or(fallback) } else { n }
        }
        None => fallback,
    }
}

fn string(vm: &mut dyn BxVM, s: &str) -> BxValue {
    BxValue::new_ptr(vm.string_new(s.to_string()))
}

// ---------------------------------------------------------------------------------------------------------------- emitter config

/// The IR light switch: a UVC extension unit control and the bytes that turn it on and off.
#[derive(Clone, Debug)]
struct Emitter {
    device: String,
    unit: u8,
    selector: u8,
    on: Vec<u8>,
    off: Vec<u8>,
}

/// Reads the emitter config: { "device": "/dev/video2", "unit": 14, "selector": 6, "on": [1, 3, 3, 0, ...], "off": [1, 3, 0, ...] }.
/// None when the file is missing or wrong in any way (no light control: liveness fails closed).
fn load_emitter(path: &str) -> Option<Emitter> {
    let raw = std::fs::read_to_string(path).ok()?;
    let field = |name: &str| -> Option<&str> {
        let key = format!("\"{name}\"");
        let at = raw.find(&key)? + key.len();
        let rest = raw[at..].trim_start().strip_prefix(':')?.trim_start();
        Some(rest)
    };
    let int = |name: &str| -> Option<u8> {
        let r = field(name)?;
        let end = r.find(|c: char| !c.is_ascii_digit()).unwrap_or(r.len());
        r[..end].parse().ok()
    };
    let bytes = |name: &str| -> Option<Vec<u8>> {
        let r = field(name)?.strip_prefix('[')?;
        let list = &r[..r.find(']')?];
        let v: Option<Vec<u8>> = list.split(',').map(|s| s.trim()).filter(|s| !s.is_empty()).map(|s| s.parse().ok()).collect();
        v.filter(|v| !v.is_empty() && v.len() <= 64)
    };
    let device = field("device")
        .and_then(|r| r.strip_prefix('"'))
        .and_then(|r| r.find('"').map(|e| r[..e].to_string()))
        .unwrap_or_default();
    let e = Emitter { device, unit: int("unit")?, selector: int("selector")?, on: bytes("on")?, off: bytes("off")? };
    if e.on.len() != e.off.len() { return None; }
    Some(e)
}

// ---------------------------------------------------------------------------------------------------------------- V4L2

const VIDIOC_QUERYCAP: c_ulong = 0x8068_5600;
const VIDIOC_ENUM_FMT: c_ulong = 0xC040_5602;
const VIDIOC_S_FMT: c_ulong = 0xC0D0_5605;
const VIDIOC_REQBUFS: c_ulong = 0xC014_5608;
const VIDIOC_QUERYBUF: c_ulong = 0xC058_5609;
const VIDIOC_QBUF: c_ulong = 0xC058_560F;
const VIDIOC_DQBUF: c_ulong = 0xC058_5611;
const VIDIOC_STREAMON: c_ulong = 0x4004_5612;
const VIDIOC_STREAMOFF: c_ulong = 0x4004_5613;
const UVCIOC_CTRL_QUERY: c_ulong = 0xC010_7521;
const CAP_VIDEO_CAPTURE: u32 = 0x1;
const CAP_STREAMING: u32 = 0x0400_0000;
const CAP_DEVICE_CAPS: u32 = 0x8000_0000;
const BUF_TYPE_CAPTURE: u32 = 1;
const MEMORY_MMAP: u32 = 1;
const UVC_SET_CUR: u8 = 0x01;
const BUFFERS: usize = 2;

const fn fourcc(s: &[u8; 4]) -> u32 { (s[0] as u32) | (s[1] as u32) << 8 | (s[2] as u32) << 16 | (s[3] as u32) << 24 }
const GREY: u32 = fourcc(b"GREY");
const YUYV: u32 = fourcc(b"YUYV");
const MJPG: u32 = fourcc(b"MJPG");
const Y16: u32 = fourcc(b"Y16 ");

#[repr(C)]
struct Capability { driver: [u8; 16], card: [u8; 32], bus_info: [u8; 32], version: u32, capabilities: u32, device_caps: u32, reserved: [u32; 3] }
#[repr(C)]
struct FormatDescription { index: u32, kind: u32, flags: u32, description: [u8; 32], pixelformat: u32, mbus_code: u32, reserved: [u32; 3] }
#[repr(C)]
#[derive(Clone, Copy)]
struct PixFormat { width: u32, height: u32, pixelformat: u32, field: u32, bytesperline: u32, sizeimage: u32, colorspace: u32, private: u32, flags: u32, ycbcr: u32, quantization: u32, transfer: u32 }
#[repr(C, align(8))]
struct Format { kind: u32, pad: u32, pix: PixFormat, rest: [u8; 152] }
#[repr(C)]
struct RequestBuffers { count: u32, kind: u32, memory: u32, capabilities: u32, flags: u8, reserved: [u8; 3] }
#[repr(C)]
#[derive(Clone, Copy)]
struct Buffer { index: u32, kind: u32, bytesused: u32, flags: u32, field: u32, pad: u32, timestamp: [i64; 2], timecode: [u32; 4], sequence: u32, memory: u32, offset: u64, length: u32, reserved2: u32, request_fd: u32, pad2: u32 }
#[repr(C)]
struct XuQuery { unit: u8, selector: u8, query: u8, size: u16, data: *mut u8 }

const _: () = assert!(std::mem::size_of::<Capability>() == 104);
const _: () = assert!(std::mem::size_of::<FormatDescription>() == 64);
const _: () = assert!(std::mem::size_of::<Format>() == 208);
const _: () = assert!(std::mem::size_of::<RequestBuffers>() == 20);
const _: () = assert!(std::mem::size_of::<Buffer>() == 88);
const _: () = assert!(std::mem::size_of::<XuQuery>() == 16);

fn zeroed<T>() -> T { unsafe { std::mem::zeroed() } }

fn ioctl<T>(fd: c_int, request: c_ulong, arg: &mut T) -> bool {
    loop {
        let r = unsafe { libc::ioctl(fd, request as _, arg as *mut T as *mut c_void) };
        if r >= 0 { return true; }
        if Error::last_os_error().raw_os_error() != Some(libc::EINTR) { return false; }
    }
}

fn cstr(bytes: &[u8]) -> String {
    let end = bytes.iter().position(|b| *b == 0).unwrap_or(bytes.len());
    String::from_utf8_lossy(&bytes[..end]).trim().to_string()
}

fn open_device(path: &str) -> Option<c_int> {
    let c = CString::new(path).ok()?;
    let fd = unsafe { libc::open(c.as_ptr(), libc::O_RDWR | libc::O_NONBLOCK | libc::O_CLOEXEC) };
    if fd < 0 { None } else { Some(fd) }
}

/// What one /dev/video node is: its name, whether it captures video, and its pixel formats.
struct Device { path: String, name: String, formats: Vec<u32> }

impl Device {
    /// An IR camera streams grey frames (GREY or Y16) or says so in its name.
    fn ir(&self) -> bool {
        self.formats.iter().any(|f| *f == GREY || *f == Y16) || self.name.contains("IR") || self.name.to_lowercase().contains("infrared")
    }
}

fn probe(path: &str) -> Option<Device> {
    let fd = open_device(path)?;
    let mut cap: Capability = zeroed();
    let ok = ioctl(fd, VIDIOC_QUERYCAP, &mut cap);
    let caps = if cap.capabilities & CAP_DEVICE_CAPS != 0 { cap.device_caps } else { cap.capabilities };
    let mut formats = vec![];
    if ok && caps & CAP_VIDEO_CAPTURE != 0 && caps & CAP_STREAMING != 0 {
        for index in 0..32 {
            let mut d: FormatDescription = zeroed();
            d.index = index;
            d.kind = BUF_TYPE_CAPTURE;
            if !ioctl(fd, VIDIOC_ENUM_FMT, &mut d) { break; }
            formats.push(d.pixelformat);
        }
    }
    unsafe { libc::close(fd) };
    if formats.is_empty() { return None; }
    Some(Device { path: path.to_string(), name: cstr(&cap.card), formats })
}

/// The video capture devices, in /dev/video number order.
fn devices() -> Vec<Device> {
    let mut nodes: Vec<(u32, String)> = std::fs::read_dir("/dev")
        .map(|d| d.flatten().filter_map(|e| {
            let n = e.file_name().to_string_lossy().into_owned();
            n.strip_prefix("video").and_then(|k| k.parse().ok()).map(|k| (k, format!("/dev/{n}")))
        }).collect())
        .unwrap_or_default();
    nodes.sort();
    nodes.iter().filter_map(|(_, p)| probe(p)).collect()
}

/// The camera to use: BXOS_FACE_DEVICE, else the emitter config's device, else the first IR camera, else the first camera.
fn pick(emitter: &Option<Emitter>) -> Option<Device> {
    let wanted = std::env::var("BXOS_FACE_DEVICE").ok().filter(|s| !s.is_empty())
        .or_else(|| emitter.as_ref().map(|e| e.device.clone()).filter(|s| !s.is_empty()));
    if let Some(path) = wanted { return probe(&path); }
    let all = devices();
    let ir = all.iter().position(|d| d.ir());
    all.into_iter().nth(ir.unwrap_or(0))
}

/// An open, streaming V4L2 camera with mmap buffers.
struct Camera { fd: c_int, maps: Vec<(*mut c_void, usize)>, format: PixFormat, emitter: Option<Emitter> }

impl Camera {
    fn open(device: &Device, emitter: Option<Emitter>) -> Result<Camera, String> {
        let fd = open_device(&device.path).ok_or_else(|| format!("camera: cannot open {}: {}", device.path, Error::last_os_error()))?;
        let mut cam = Camera { fd, maps: vec![], format: zeroed(), emitter };
        let pixel = [GREY, YUYV, MJPG].into_iter().find(|p| device.formats.contains(p)).ok_or("camera: no GREY, YUYV or MJPG format")?;
        let mut f: Format = zeroed();
        f.kind = BUF_TYPE_CAPTURE;
        f.pix.width = 640;
        f.pix.height = 480;
        f.pix.pixelformat = pixel;
        f.pix.field = 1; // V4L2_FIELD_NONE
        if !ioctl(fd, VIDIOC_S_FMT, &mut f) { return Err(format!("camera: cannot set the format: {}", Error::last_os_error())); }
        cam.format = f.pix;
        let mut req: RequestBuffers = zeroed();
        req.count = BUFFERS as u32;
        req.kind = BUF_TYPE_CAPTURE;
        req.memory = MEMORY_MMAP;
        if !ioctl(fd, VIDIOC_REQBUFS, &mut req) || req.count == 0 { return Err("camera: no capture buffers".into()); }
        for index in 0..req.count {
            let mut b: Buffer = zeroed();
            b.index = index;
            b.kind = BUF_TYPE_CAPTURE;
            b.memory = MEMORY_MMAP;
            if !ioctl(fd, VIDIOC_QUERYBUF, &mut b) { return Err("camera: cannot query a buffer".into()); }
            let p = unsafe { libc::mmap(std::ptr::null_mut(), b.length as usize, libc::PROT_READ | libc::PROT_WRITE, libc::MAP_SHARED, fd, (b.offset & 0xFFFF_FFFF) as libc::off_t) };
            if p == libc::MAP_FAILED { return Err("camera: cannot map a buffer".into()); }
            cam.maps.push((p, b.length as usize));
            if !ioctl(fd, VIDIOC_QBUF, &mut b) { return Err("camera: cannot queue a buffer".into()); }
        }
        let mut kind: c_int = BUF_TYPE_CAPTURE as c_int;
        if !ioctl(fd, VIDIOC_STREAMON, &mut kind) { return Err(format!("camera: cannot start: {}", Error::last_os_error())); }
        Ok(cam)
    }

    /// Sets the IR light on or off; false when there is no config or the camera refuses.
    fn light(&self, on: bool) -> bool {
        let Some(e) = &self.emitter else { return false };
        let mut data = if on { e.on.clone() } else { e.off.clone() };
        let mut q = XuQuery { unit: e.unit, selector: e.selector, query: UVC_SET_CUR, size: data.len() as u16, data: data.as_mut_ptr() };
        ioctl(self.fd, UVCIOC_CTRL_QUERY, &mut q)
    }

    /// The next frame as grey pixels, waiting at most until `until`.
    fn frame(&self, until: Instant) -> Result<GrayImage, String> {
        loop {
            let left = until.saturating_duration_since(Instant::now()).as_millis() as c_int;
            if left <= 0 { return Err("timeout".into()); }
            let mut p = libc::pollfd { fd: self.fd, events: libc::POLLIN, revents: 0 };
            let r = unsafe { libc::poll(&mut p, 1, left) };
            if r == 0 { return Err("timeout".into()); }
            if r < 0 { if Error::last_os_error().raw_os_error() == Some(libc::EINTR) { continue; } return Err("camera: poll failed".into()); }
            let mut b: Buffer = zeroed();
            b.kind = BUF_TYPE_CAPTURE;
            b.memory = MEMORY_MMAP;
            if !ioctl(self.fd, VIDIOC_DQBUF, &mut b) {
                if Error::last_os_error().raw_os_error() == Some(libc::EAGAIN) { continue; }
                return Err(format!("camera: cannot read a frame: {}", Error::last_os_error()));
            }
            let (ptr, len) = self.maps[b.index as usize];
            let bytes = unsafe { std::slice::from_raw_parts(ptr as *const u8, (b.bytesused as usize).min(len)) }.to_vec();
            ioctl(self.fd, VIDIOC_QBUF, &mut b);
            return self.decode(&bytes);
        }
    }

    fn decode(&self, bytes: &[u8]) -> Result<GrayImage, String> {
        let (w, h) = (self.format.width, self.format.height);
        let stride = (self.format.bytesperline as usize).max(w as usize);
        match self.format.pixelformat {
            GREY => Ok(GrayImage::from_fn(w, h, |x, y| image::Luma([*bytes.get(y as usize * stride + x as usize).unwrap_or(&0)]))),
            YUYV => {
                let stride = (self.format.bytesperline as usize).max(w as usize * 2);
                Ok(GrayImage::from_fn(w, h, |x, y| image::Luma([*bytes.get(y as usize * stride + x as usize * 2).unwrap_or(&0)])))
            }
            _ => image::load_from_memory_with_format(bytes, image::ImageFormat::Jpeg).map(|i| i.to_luma8()).map_err(|e| format!("camera: bad frame: {e}")),
        }
    }

    /// One frame with the light on and one with it off, in a random order so a replay cannot follow the pattern. The first frames
    /// after a switch are dropped: they were exposed before the light changed.
    fn pair(&self, until: Instant) -> Result<(GrayImage, Option<GrayImage>), String> {
        if self.emitter.is_none() { return Ok((self.frame(until)?, None)); }
        let on_first = random_bit();
        let mut shots: [Option<GrayImage>; 2] = [None, None];
        for step in 0..2 {
            let on = (step == 0) == on_first;
            if !self.light(on) { return Ok((self.frame(until)?, None)); }
            for _ in 0..2 { self.frame(until)?; }
            shots[if on { 0 } else { 1 }] = Some(self.frame(until)?);
        }
        self.light(false);
        Ok((shots[0].take().unwrap(), shots[1].take()))
    }
}

impl Drop for Camera {
    fn drop(&mut self) {
        self.light(false);
        let mut kind: c_int = BUF_TYPE_CAPTURE as c_int;
        ioctl(self.fd, VIDIOC_STREAMOFF, &mut kind);
        for (p, len) in &self.maps { unsafe { libc::munmap(*p, *len) }; }
        unsafe { libc::close(self.fd) };
    }
}

fn random_bit() -> bool {
    let mut b = [0u8; 1];
    std::fs::File::open("/dev/urandom").and_then(|mut f| f.read_exact(&mut b)).map(|_| b[0] & 1 == 1).unwrap_or(true)
}

// ---------------------------------------------------------------------------------------------------------------- frame source

/// Where frames come from: a folder of recorded pairs (tests) or the camera.
enum Source {
    Folder { pairs: Vec<(String, String)>, next: usize, emitter: bool },
    Camera(Camera),
}

impl Source {
    fn open(emitter_path: &str) -> Result<Source, String> {
        let emitter = load_emitter(emitter_path);
        if let Ok(folder) = std::env::var("BXOS_FACE_FRAMES") {
            let mut ons: Vec<String> = std::fs::read_dir(&folder)
                .map_err(|e| format!("camera: {folder}: {e}"))?
                .flatten()
                .map(|e| e.file_name().to_string_lossy().into_owned())
                .filter(|n| n.ends_with("-on.png"))
                .collect();
            ons.sort();
            let pairs = ons.iter().map(|n| (format!("{folder}/{n}"), format!("{folder}/{}", n.replace("-on.png", "-off.png")))).collect();
            return Ok(Source::Folder { pairs, next: 0, emitter: emitter.is_some() });
        }
        let device = pick(&emitter).ok_or("camera: no camera")?;
        Ok(Source::Camera(Camera::open(&device, emitter)?))
    }

    fn pair(&mut self, until: Instant) -> Result<(GrayImage, Option<GrayImage>), String> {
        match self {
            Source::Camera(c) => c.pair(until),
            Source::Folder { pairs, next, emitter } => {
                if pairs.is_empty() {
                    std::thread::sleep(until.saturating_duration_since(Instant::now()));
                    return Err("timeout".into());
                }
                let (on, off) = pairs[*next % pairs.len()].clone();
                *next += 1;
                let load = |p: &str| image::open(p).map(|i| i.to_luma8()).map_err(|e| format!("camera: {p}: {e}"));
                let on = load(&on)?;
                Ok((on, if *emitter { Some(load(&off)?) } else { None }))
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------- models

struct Models { dir: String, detector: Session, recognizer: Session }

struct Face { score: f32, marks: [[f32; 2]; 5] }

fn load_models(dir: &str) -> Result<Models, String> {
    let make = |file: &str| -> Result<Session, String> {
        Session::builder()
            .and_then(|b| b.with_intra_threads(1))
            .and_then(|b| b.commit_from_file(format!("{dir}/{file}")))
            .map_err(|e| format!("models: {file}: {e}"))
    };
    Ok(Models { dir: dir.to_string(), detector: make(DETECTOR)?, recognizer: make(RECOGNIZER)? })
}

/// YuNet: the most confident face, with its five landmarks in image pixels.
fn detect(s: &mut Session, img: &RgbImage) -> Result<Option<Face>, String> {
    let scale = 640.0 / img.width().max(img.height()) as f32;
    let (w, h) = ((img.width() as f32 * scale) as u32, (img.height() as f32 * scale) as u32);
    let r = image::imageops::resize(img, w.max(1), h.max(1), FilterType::Triangle);
    let mut a = Array4::<f32>::zeros((1, 3, 640, 640));
    for (x, y, p) in r.enumerate_pixels() {
        // BGR, 0..255
        a[[0, 0, y as usize, x as usize]] = p[2] as f32;
        a[[0, 1, y as usize, x as usize]] = p[1] as f32;
        a[[0, 2, y as usize, x as usize]] = p[0] as f32;
    }
    let input = Tensor::from_array(a).map_err(|e| e.to_string())?;
    let out = s.run(ort::inputs!["input" => input]).map_err(|e| e.to_string())?;
    let mut best: Option<Face> = None;
    for stride in [8usize, 16, 32] {
        let cols = 640 / stride;
        let get = |name: String| out[name.as_str()].try_extract_tensor::<f32>().map(|(_, v)| v.to_vec()).map_err(|e| e.to_string());
        let cls = get(format!("cls_{stride}"))?;
        let obj = get(format!("obj_{stride}"))?;
        let kps = get(format!("kps_{stride}"))?;
        for i in 0..cls.len() {
            let sc = (cls[i].clamp(0.0, 1.0) * obj[i].clamp(0.0, 1.0)).sqrt();
            if sc < MIN_DETECTION || best.as_ref().is_some_and(|b| b.score >= sc) { continue; }
            let (row, col) = ((i / cols) as f32, (i % cols) as f32);
            let mut k = [[0f32; 2]; 5];
            for (n, mark) in k.iter_mut().enumerate() {
                *mark = [(kps[i * 10 + 2 * n] + col) * stride as f32 / scale, (kps[i * 10 + 2 * n + 1] + row) * stride as f32 / scale];
            }
            best = Some(Face { score: sc, marks: k });
        }
    }
    Ok(best)
}

/// A similarity transform (least squares) from the 112 x 112 template to the landmarks, then bilinear sampling.
fn align(img: &RgbImage, k: &[[f32; 2]; 5]) -> RgbImage {
    let (mut mx, mut my, mut mu, mut mv) = (0.0, 0.0, 0.0, 0.0);
    for n in 0..5 { mx += ALIGNED[n][0]; my += ALIGNED[n][1]; mu += k[n][0]; mv += k[n][1]; }
    let (mx, my, mu, mv) = (mx / 5.0, my / 5.0, mu / 5.0, mv / 5.0);
    let (mut num_a, mut num_b, mut den) = (0.0, 0.0, 0.0);
    for n in 0..5 {
        let (xc, yc, uc, vc) = (ALIGNED[n][0] - mx, ALIGNED[n][1] - my, k[n][0] - mu, k[n][1] - mv);
        num_a += xc * uc + yc * vc;
        num_b += xc * vc - yc * uc;
        den += xc * xc + yc * yc;
    }
    let (a, b) = (num_a / den, num_b / den);
    let (tx, ty) = (mu - a * mx + b * my, mv - b * mx - a * my);
    let mut out = RgbImage::new(112, 112);
    for (x, y, p) in out.enumerate_pixels_mut() {
        let (xf, yf) = (x as f32, y as f32);
        let (sx, sy) = (a * xf - b * yf + tx, b * xf + a * yf + ty);
        let (x0, y0) = (sx.floor(), sy.floor());
        let (fx, fy) = (sx - x0, sy - y0);
        let get = |xx: f32, yy: f32, c: usize| -> f32 {
            if xx < 0.0 || yy < 0.0 || xx >= img.width() as f32 || yy >= img.height() as f32 { 0.0 } else { img.get_pixel(xx as u32, yy as u32)[c] as f32 }
        };
        for c in 0..3 {
            let v = get(x0, y0, c) * (1.0 - fx) * (1.0 - fy) + get(x0 + 1.0, y0, c) * fx * (1.0 - fy) + get(x0, y0 + 1.0, c) * (1.0 - fx) * fy + get(x0 + 1.0, y0 + 1.0, c) * fx * fy;
            p[c] = v.round().clamp(0.0, 255.0) as u8;
        }
    }
    out
}

/// SFace: the 128-number embedding of an aligned face, scaled to length 1 (so a dot product is the cosine similarity).
fn embed(s: &mut Session, face: &RgbImage) -> Result<Vec<f32>, String> {
    let mut a = Array4::<f32>::zeros((1, 3, 112, 112));
    for (x, y, p) in face.enumerate_pixels() {
        for c in 0..3 { a[[0, c, y as usize, x as usize]] = p[c] as f32; }
    }
    let input = Tensor::from_array(a).map_err(|e| e.to_string())?;
    let out = s.run(ort::inputs!["data" => input]).map_err(|e| e.to_string())?;
    let (_, v) = out["fc1"].try_extract_tensor::<f32>().map_err(|e| e.to_string())?;
    let n = v.iter().map(|x| x * x).sum::<f32>().sqrt().max(1e-6);
    Ok(v.iter().map(|x| x / n).collect())
}

/// The mean brightness (0..255) of the skin between the eyes and the mouth: the box around the landmarks, a little larger.
fn face_light(img: &GrayImage, k: &[[f32; 2]; 5]) -> f64 {
    let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
    for m in k { x0 = x0.min(m[0]); y0 = y0.min(m[1]); x1 = x1.max(m[0]); y1 = y1.max(m[1]); }
    let (mw, mh) = ((x1 - x0) * 0.2, (y1 - y0) * 0.2);
    let clamp_x = |v: f32| v.clamp(0.0, img.width().saturating_sub(1) as f32) as u32;
    let clamp_y = |v: f32| v.clamp(0.0, img.height().saturating_sub(1) as f32) as u32;
    let (ax, ay, bx, by) = (clamp_x(x0 - mw), clamp_y(y0 - mh), clamp_x(x1 + mw), clamp_y(y1 + mh));
    let (mut sum, mut n) = (0u64, 0u64);
    for y in ay..=by { for x in ax..=bx { sum += img.get_pixel(x, y)[0] as u64; n += 1; } }
    if n == 0 { 0.0 } else { sum as f64 / n as f64 }
}

// ---------------------------------------------------------------------------------------------------------------- state

thread_local! {
    static MODELS: RefCell<Option<Models>> = const { RefCell::new(None) };
    static SOURCE: RefCell<Option<(String, Source)>> = const { RefCell::new(None) };
}

// ---------------------------------------------------------------------------------------------------------------- BIFs

pub fn face_camera(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let emitter_path = text(vm, args, 0);
    let emitter = load_emitter(&emitter_path);
    let s = vm.struct_new();
    let (present, name, device, ir) = if let Ok(folder) = std::env::var("BXOS_FACE_FRAMES") {
        (true, "Recorded frames".to_string(), folder, true)
    } else {
        match pick(&emitter) {
            Some(d) => { let ir = d.ir(); (true, d.name, d.path, ir) }
            None => (false, String::new(), String::new(), false),
        }
    };
    vm.struct_set(s, "present", BxValue::new_bool(present));
    let v = string(vm, &name);
    vm.struct_set(s, "name", v);
    let v = string(vm, &device);
    vm.struct_set(s, "device", v);
    vm.struct_set(s, "ir", BxValue::new_bool(ir));
    vm.struct_set(s, "emitter", BxValue::new_bool(emitter.is_some()));
    Ok(BxValue::new_ptr(s))
}

pub fn face_capture(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let started = Instant::now();
    let models_dir = text(vm, args, 0);
    let emitter_path = text(vm, args, 1);
    let until = started + Duration::from_millis(number(vm, args, 2, 5000.0).max(1.0) as u64);
    let result = capture(&models_dir, &emitter_path, until);
    let s = vm.struct_new();
    let (face, score, on, off, embedding, error) = match result {
        Ok(Some((f, on, off, e))) => (true, f.score as f64, on, off, e, String::new()),
        Ok(None) => (false, 0.0, -1.0, -1.0, vec![], String::new()),
        Err(e) => (false, 0.0, -1.0, -1.0, vec![], e),
    };
    vm.struct_set(s, "face", BxValue::new_bool(face));
    vm.struct_set(s, "score", BxValue::new_number((score * 1000.0).round() / 1000.0));
    vm.struct_set(s, "on", BxValue::new_number((on * 10.0).round() / 10.0));
    vm.struct_set(s, "off", BxValue::new_number((off * 10.0).round() / 10.0));
    let list = vm.array_new();
    for x in embedding { vm.array_push(list, BxValue::new_number(x as f64)); }
    vm.struct_set(s, "embedding", BxValue::new_ptr(list));
    vm.struct_set(s, "ms", BxValue::new_number(started.elapsed().as_millis() as f64));
    let v = string(vm, &error);
    vm.struct_set(s, "error", v);
    Ok(BxValue::new_ptr(s))
}

type Shot = (Face, f64, f64, Vec<f32>);

fn capture(models_dir: &str, emitter_path: &str, until: Instant) -> Result<Option<Shot>, String> {
    MODELS.with(|m| -> Result<(), String> {
        let mut m = m.borrow_mut();
        if m.as_ref().map(|x| x.dir != models_dir).unwrap_or(true) { *m = Some(load_models(models_dir)?); }
        Ok(())
    })?;
    let (on, off) = SOURCE.with(|s| -> Result<(GrayImage, Option<GrayImage>), String> {
        let mut s = s.borrow_mut();
        if s.as_ref().map(|x| x.0 != emitter_path).unwrap_or(true) { *s = None; *s = Some((emitter_path.to_string(), Source::open(emitter_path)?)); }
        s.as_mut().unwrap().1.pair(until)
    })?;
    MODELS.with(|m| {
        let mut m = m.borrow_mut();
        let models = m.as_mut().unwrap();
        let rgb = image::DynamicImage::ImageLuma8(on.clone()).to_rgb8();
        let Some(face) = detect(&mut models.detector, &rgb)? else { return Ok(None) };
        let lit = face_light(&on, &face.marks);
        let dark = match &off {
            Some(o) if o.dimensions() == on.dimensions() => face_light(o, &face.marks),
            _ => -1.0,
        };
        let e = embed(&mut models.recognizer, &align(&rgb, &face.marks))?;
        Ok(Some((face, lit, dark, e)))
    })
}

pub fn face_release(_vm: &mut dyn BxVM, _args: &[BxValue]) -> Result<BxValue, String> {
    SOURCE.with(|s| *s.borrow_mut() = None);
    Ok(BxValue::new_null())
}

pub fn face_fetch(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let (url, dest, want) = (text(vm, args, 0), text(vm, args, 1), text(vm, args, 2).to_lowercase());
    let result = fetch(&url, &dest, &want);
    let s = vm.struct_new();
    vm.struct_set(s, "ok", BxValue::new_bool(result.is_ok()));
    vm.struct_set(s, "size", BxValue::new_number(*result.as_ref().unwrap_or(&0) as f64));
    let v = string(vm, result.err().as_deref().unwrap_or(""));
    vm.struct_set(s, "error", v);
    Ok(BxValue::new_ptr(s))
}

fn fetch(url: &str, dest: &str, want: &str) -> Result<u64, String> {
    if !(url.starts_with("https://") || url.starts_with("file://")) { return Err(format!("not an https url: {url}")); }
    let part = format!("{dest}.part");
    if let Some(parent) = std::path::Path::new(dest).parent() { std::fs::create_dir_all(parent).map_err(|e| e.to_string())?; }
    let status = std::process::Command::new("curl")
        .args(["-fsSL", "--retry", "3", "--connect-timeout", "20", "--max-time", "900", "-o", &part, "--", url])
        .status()
        .map_err(|e| format!("curl: {e}"))?;
    if !status.success() {
        let _ = std::fs::remove_file(&part);
        return Err(format!("download failed (curl exit {}): {url}", status.code().unwrap_or(-1)));
    }
    let got = sha256(&part);
    if got != want {
        let _ = std::fs::remove_file(&part);
        return Err(format!("checksum mismatch for {url}: got {got}, want {want}"));
    }
    std::fs::set_permissions(&part, std::fs::Permissions::from_mode(0o644)).map_err(|e| e.to_string())?;
    std::fs::rename(&part, dest).map_err(|e| e.to_string())?;
    Ok(std::fs::metadata(dest).map(|m| m.len()).unwrap_or(0))
}

fn sha256(path: &str) -> String {
    let Ok(mut f) = std::fs::File::open(path) else { return String::new() };
    let mut h = Sha256::new();
    let mut buf = vec![0u8; 1 << 16];
    loop {
        match f.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => h.update(&buf[..n]),
            Err(_) => return String::new(),
        }
    }
    h.finalize().iter().map(|b| format!("{b:02x}")).collect()
}

pub fn face_sha256(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let p = text(vm, args, 0);
    let h = sha256(&p);
    Ok(string(vm, &h))
}

pub fn face_write_secret(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let (path, body) = (text(vm, args, 0), text(vm, args, 1));
    let p = std::path::Path::new(&path);
    if let Some(parent) = p.parent() {
        std::fs::create_dir_all(parent).map_err(|e| format!("faceWriteSecret: {e}"))?;
        std::fs::set_permissions(parent, std::fs::Permissions::from_mode(0o700)).map_err(|e| format!("faceWriteSecret: {e}"))?;
    }
    let tmp = format!("{path}.tmp");
    let _ = std::fs::remove_file(&tmp);
    let mut f = std::fs::OpenOptions::new().write(true).create_new(true).mode(0o600).open(&tmp).map_err(|e| format!("faceWriteSecret: {e}"))?;
    f.write_all(body.as_bytes()).and_then(|_| f.sync_all()).map_err(|e| format!("faceWriteSecret: {e}"))?;
    std::fs::rename(&tmp, &path).map_err(|e| format!("faceWriteSecret: {e}"))?;
    Ok(BxValue::new_bool(true))
}

pub fn face_now(_vm: &mut dyn BxVM, _args: &[BxValue]) -> Result<BxValue, String> {
    Ok(BxValue::new_number(SystemTime::now().duration_since(UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0) as f64))
}

pub fn register_bifs() -> HashMap<String, BxNativeFunction> {
    let mut m: HashMap<String, BxNativeFunction> = HashMap::new();
    m.insert("facecamera".into(), face_camera);
    m.insert("facecapture".into(), face_capture);
    m.insert("facerelease".into(), face_release);
    m.insert("facefetch".into(), face_fetch);
    m.insert("facesha256".into(), face_sha256);
    m.insert("facewritesecret".into(), face_write_secret);
    m.insert("facenow".into(), face_now);
    m
}
