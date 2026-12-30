//! pam_bxos_face: BxOS face sign-in for PAM. It asks the bxos-face service over its Unix socket; there is no camera or model code in
//! the PAM process. The line `bxos security face on login` writes into /etc/pam.d/greetd:
//!
//!     auth sufficient pam_bxos_face.so services=greetd timeout=5 # bxos face
//!
//! Arguments: services=LIST (comma separated PAM service names it answers for; anything else is ignored), timeout=SECONDS (how long
//! to wait for the answer, 1 to 30, default 5), socket=PATH (default /run/bxos/face.sock).
//! Only the answer {"result":"match"} signs in. "nomatch" is an authentication error and anything else (no service, no camera, a
//! timeout, an unlisted service, a user name with odd characters) is PAM_IGNORE: with `sufficient`, both fall through to the password.
use std::ffi::{c_char, c_int, c_void, CStr};
use std::io::{BufRead, BufReader, Write};
use std::os::unix::net::UnixStream;
use std::time::Duration;

const PAM_SUCCESS: c_int = 0;
const PAM_AUTH_ERR: c_int = 7;
const PAM_IGNORE: c_int = 25;
const PAM_SERVICE: c_int = 1;

extern "C" {
    fn pam_get_user(h: *mut c_void, user: *mut *const c_char, prompt: *const c_char) -> c_int;
    fn pam_get_item(h: *const c_void, item: c_int, out: *mut *const c_void) -> c_int;
}

unsafe fn args(argc: c_int, argv: *const *const c_char) -> Vec<String> {
    (0..argc as isize).map(|i| CStr::from_ptr(*argv.offset(i)).to_string_lossy().into_owned()).collect()
}

fn arg<'a>(a: &'a [String], key: &str, def: &'a str) -> &'a str {
    a.iter().find_map(|s| s.strip_prefix(key).and_then(|r| r.strip_prefix('='))).unwrap_or(def)
}

/// Only letters, digits, dot, dash and underscore: nothing that can break the one-line request.
fn safe(s: &str) -> bool {
    !s.is_empty() && s.len() <= 64 && !s.starts_with(['.', '-']) && s.chars().all(|c| c.is_ascii_alphanumeric() || "._-".contains(c))
}

fn ask(socket: &str, user: &str, service: &str, secs: u64) -> std::io::Result<String> {
    let mut s = UnixStream::connect(socket)?;
    s.set_read_timeout(Some(Duration::from_secs(secs)))?;
    s.set_write_timeout(Some(Duration::from_secs(2)))?;
    writeln!(s, "{{\"op\":\"verify\",\"user\":\"{user}\",\"service\":\"{service}\"}}")?;
    let mut line = String::new();
    BufReader::new(s).read_line(&mut line)?;
    Ok(line.trim().to_string())
}

#[no_mangle]
pub unsafe extern "C" fn pam_sm_authenticate(h: *mut c_void, _f: c_int, argc: c_int, argv: *const *const c_char) -> c_int {
    let a = args(argc, argv);
    let mut u: *const c_char = std::ptr::null();
    if pam_get_user(h, &mut u, std::ptr::null()) != PAM_SUCCESS || u.is_null() { return PAM_IGNORE; }
    let mut sv: *const c_void = std::ptr::null();
    if pam_get_item(h, PAM_SERVICE, &mut sv) != PAM_SUCCESS || sv.is_null() { return PAM_IGNORE; }
    let user = CStr::from_ptr(u).to_string_lossy().into_owned();
    let service = CStr::from_ptr(sv as *const c_char).to_string_lossy().into_owned();
    // the policy lives here too: face never answers for sudo, polkit or anything not listed
    if !safe(&user) || !arg(&a, "services", "").split(',').any(|s| s == service) { return PAM_IGNORE; }
    let secs = arg(&a, "timeout", "5").parse::<u64>().unwrap_or(5).clamp(1, 30);
    match ask(arg(&a, "socket", "/run/bxos/face.sock"), &user, &service, secs).as_deref() {
        Ok("{\"result\":\"match\"}") => PAM_SUCCESS,
        Ok("{\"result\":\"nomatch\"}") => PAM_AUTH_ERR,
        _ => PAM_IGNORE, // no service, no camera, timeout: fall through to the password
    }
}

#[no_mangle]
pub extern "C" fn pam_sm_setcred(_h: *mut c_void, _f: c_int, _c: c_int, _v: *const *const c_char) -> c_int { PAM_SUCCESS }
