//! Test helper for tests/face-pam-test.sh and tests/face-cli-test.sh (never packaged): a fake bxos-face service and a client.
//!
//!   face_socket serve PATH ANSWER [DELAY_MS]   answers every request line with ANSWER after DELAY_MS, and appends the request to PATH.log
//!   face_socket ask PATH LINE                  sends LINE, prints the answer line (exit 1 when there is none within 10 s)
use std::io::{BufRead, BufReader, Write};
use std::os::unix::fs::PermissionsExt;
use std::os::unix::net::{UnixListener, UnixStream};
use std::time::Duration;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    match args.get(1).map(String::as_str) {
        Some("serve") if args.len() >= 4 => serve(&args[2], &args[3], args.get(4).and_then(|d| d.parse().ok()).unwrap_or(0)),
        Some("ask") if args.len() >= 4 => ask(&args[2], &args[3]),
        _ => {
            eprintln!("usage: face_socket serve PATH ANSWER [DELAY_MS] | ask PATH LINE");
            std::process::exit(2);
        }
    }
}

fn serve(path: &str, answer: &str, delay: u64) {
    let _ = std::fs::remove_file(path);
    let listener = UnixListener::bind(path).expect("bind");
    std::fs::set_permissions(path, std::fs::Permissions::from_mode(0o666)).expect("chmod");
    for stream in listener.incoming().flatten() {
        let mut line = String::new();
        let mut reader = BufReader::new(stream.try_clone().expect("clone"));
        if reader.read_line(&mut line).is_err() { continue; }
        if let Ok(mut log) = std::fs::OpenOptions::new().create(true).append(true).open(format!("{path}.log")) {
            let _ = log.write_all(line.as_bytes());
        }
        std::thread::sleep(Duration::from_millis(delay));
        let mut s = stream;
        let _ = writeln!(s, "{answer}");
    }
}

fn ask(path: &str, line: &str) {
    let mut s = UnixStream::connect(path).unwrap_or_else(|e| {
        eprintln!("connect {path}: {e}");
        std::process::exit(1);
    });
    s.set_read_timeout(Some(Duration::from_secs(10))).ok();
    writeln!(s, "{line}").expect("write");
    let mut answer = String::new();
    if BufReader::new(s).read_line(&mut answer).unwrap_or(0) == 0 {
        eprintln!("no answer");
        std::process::exit(1);
    }
    print!("{answer}");
}
