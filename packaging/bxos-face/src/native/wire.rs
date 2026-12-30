//! The socket side of `bxos-face serve` (MatchBox Native Fusion): one JSON line in, one out, and who is asking (SO_PEERCRED).
//!
//! wireListen(path, mode)            the listening socket: fd 3 from systemd socket activation (LISTEN_PID is us), else binds path
//! wireAccept(fd, timeoutMs)         { fd, uid, pid } of the next client, or null when none came in time (the service then exits)
//! wireReadLine(fd, timeoutMs, max)  one line without its newline, or null (timeout, end of stream, longer than max)
//! wireWrite(fd, text)               writes all of it (2 s at most); the byte count, -1 on an error
//! wireClose(fd)
//! wireUid(name)                     the uid of a user name, -1 when there is no such user
use matchbox_vm::types::{BxNativeFunction, BxVM, BxValue};
use std::collections::HashMap;
use std::ffi::CString;
use std::io::Error;
use std::os::raw::{c_int, c_void};
use std::time::{Duration, Instant};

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

/// Waits for one descriptor; true when the events came in time.
fn wait(fd: c_int, events: i16, until: Instant) -> bool {
    loop {
        let left = until.saturating_duration_since(Instant::now()).as_millis() as c_int;
        if left <= 0 { return false; }
        let mut p = libc::pollfd { fd, events, revents: 0 };
        let r = unsafe { libc::poll(&mut p, 1, left) };
        if r < 0 && Error::last_os_error().raw_os_error() == Some(libc::EINTR) { continue; }
        return r > 0;
    }
}

pub fn wire_listen(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let path = text(vm, args, 0);
    let mode = number(vm, args, 1, 0o666 as f64) as libc::mode_t;
    // systemd socket activation: the socket is fd 3 when LISTEN_PID names this process
    let pid = std::env::var("LISTEN_PID").ok().and_then(|v| v.parse::<i32>().ok());
    let count = std::env::var("LISTEN_FDS").ok().and_then(|v| v.parse::<i32>().ok()).unwrap_or(0);
    if pid == Some(unsafe { libc::getpid() }) && count >= 1 {
        unsafe { libc::fcntl(3, libc::F_SETFD, libc::FD_CLOEXEC) };
        return Ok(BxValue::new_number(3.0));
    }
    let mut addr: libc::sockaddr_un = unsafe { std::mem::zeroed() };
    addr.sun_family = libc::AF_UNIX as libc::sa_family_t;
    if path.is_empty() || path.len() >= addr.sun_path.len() { return Err("wireListen: the socket path is empty or too long".into()); }
    for (i, b) in path.bytes().enumerate() { addr.sun_path[i] = b as libc::c_char; }
    let c = CString::new(path.clone()).map_err(|_| "wireListen: NUL in the path")?;
    unsafe { libc::unlink(c.as_ptr()) };
    let fd = unsafe { libc::socket(libc::AF_UNIX, libc::SOCK_STREAM | libc::SOCK_CLOEXEC, 0) };
    if fd < 0 { return Err(format!("wireListen: {}", Error::last_os_error())); }
    let len = std::mem::size_of::<libc::sockaddr_un>() as libc::socklen_t;
    if unsafe { libc::bind(fd, &addr as *const _ as *const libc::sockaddr, len) } < 0 || unsafe { libc::listen(fd, 16) } < 0 {
        let e = Error::last_os_error();
        unsafe { libc::close(fd) };
        return Err(format!("wireListen: {path}: {e}"));
    }
    unsafe { libc::chmod(c.as_ptr(), mode) };
    Ok(BxValue::new_number(fd as f64))
}

pub fn wire_accept(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let fd = number(vm, args, 0, -1.0) as c_int;
    let until = Instant::now() + Duration::from_millis(number(vm, args, 1, 30000.0).max(0.0) as u64);
    loop {
        if !wait(fd, libc::POLLIN, until) { return Ok(BxValue::new_null()); }
        let c = unsafe { libc::accept4(fd, std::ptr::null_mut(), std::ptr::null_mut(), libc::SOCK_CLOEXEC) };
        if c < 0 { continue; }
        let mut cred: libc::ucred = unsafe { std::mem::zeroed() };
        let mut len = std::mem::size_of::<libc::ucred>() as libc::socklen_t;
        if unsafe { libc::getsockopt(c, libc::SOL_SOCKET, libc::SO_PEERCRED, &mut cred as *mut _ as *mut c_void, &mut len) } < 0 {
            unsafe { libc::close(c) };
            continue;
        }
        let s = vm.struct_new();
        vm.struct_set(s, "fd", BxValue::new_number(c as f64));
        vm.struct_set(s, "uid", BxValue::new_number(cred.uid as f64));
        vm.struct_set(s, "pid", BxValue::new_number(cred.pid as f64));
        return Ok(BxValue::new_ptr(s));
    }
}

pub fn wire_read_line(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let fd = number(vm, args, 0, -1.0) as c_int;
    let until = Instant::now() + Duration::from_millis(number(vm, args, 1, 2000.0).max(0.0) as u64);
    let max = number(vm, args, 2, 4096.0).max(1.0) as usize;
    let mut line: Vec<u8> = vec![];
    let mut byte = [0u8; 1];
    loop {
        if !wait(fd, libc::POLLIN, until) { return Ok(BxValue::new_null()); }
        let n = unsafe { libc::recv(fd, byte.as_mut_ptr() as *mut c_void, 1, libc::MSG_DONTWAIT) };
        if n < 0 {
            match Error::last_os_error().raw_os_error() {
                Some(libc::EAGAIN) | Some(libc::EINTR) => continue,
                _ => return Ok(BxValue::new_null()),
            }
        }
        if n == 0 { return Ok(BxValue::new_null()); }
        if byte[0] == b'\n' { break; }
        line.push(byte[0]);
        if line.len() > max { return Ok(BxValue::new_null()); }
    }
    let s = String::from_utf8_lossy(&line).trim_end_matches('\r').to_string();
    Ok(BxValue::new_ptr(vm.string_new(s)))
}

pub fn wire_write(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let fd = number(vm, args, 0, -1.0) as c_int;
    let data = text(vm, args, 1).into_bytes();
    let until = Instant::now() + Duration::from_secs(2);
    let mut done = 0usize;
    while done < data.len() {
        let n = unsafe { libc::send(fd, data[done..].as_ptr() as *const c_void, data.len() - done, libc::MSG_DONTWAIT | libc::MSG_NOSIGNAL) };
        if n > 0 { done += n as usize; continue; }
        let code = Error::last_os_error().raw_os_error();
        if code != Some(libc::EAGAIN) && code != Some(libc::EINTR) { return Ok(BxValue::new_number(-1.0)); }
        if !wait(fd, libc::POLLOUT, until) { return Ok(BxValue::new_number(-1.0)); }
    }
    Ok(BxValue::new_number(done as f64))
}

pub fn wire_close(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let fd = number(vm, args, 0, -1.0) as c_int;
    if fd > 2 { unsafe { libc::close(fd) }; }
    Ok(BxValue::new_null())
}

pub fn wire_uid(vm: &mut dyn BxVM, args: &[BxValue]) -> Result<BxValue, String> {
    let name = text(vm, args, 0);
    let Ok(c) = CString::new(name) else { return Ok(BxValue::new_number(-1.0)) };
    let mut pw: libc::passwd = unsafe { std::mem::zeroed() };
    let mut buf = vec![0 as libc::c_char; 16384];
    let mut out: *mut libc::passwd = std::ptr::null_mut();
    let r = unsafe { libc::getpwnam_r(c.as_ptr(), &mut pw, buf.as_mut_ptr(), buf.len(), &mut out) };
    if r != 0 || out.is_null() { return Ok(BxValue::new_number(-1.0)); }
    Ok(BxValue::new_number(pw.pw_uid as f64))
}

pub fn register_bifs() -> HashMap<String, BxNativeFunction> {
    let mut m: HashMap<String, BxNativeFunction> = HashMap::new();
    m.insert("wirelisten".into(), wire_listen);
    m.insert("wireaccept".into(), wire_accept);
    m.insert("wirereadline".into(), wire_read_line);
    m.insert("wirewrite".into(), wire_write);
    m.insert("wireclose".into(), wire_close);
    m.insert("wireuid".into(), wire_uid);
    m
}
