import { List, ActionPanel, Action, showToast, Toast } from "@vicinae/api";
import { execFile } from "node:child_process";
import { useEffect, useState } from "react";

// Runs a bxrig command with --json and returns the parsed envelope.
function bxrig(args: string[]): Promise<any> {
  return new Promise((resolve, reject) => {
    execFile("bxrig", [...args, "--json"], { timeout: 30000 }, (err, stdout) => {
      if (err && !stdout) return reject(err);
      try { resolve(JSON.parse(stdout)); } catch (e) { reject(e); }
    });
  });
}

export default function Command() {
  const [rows, setRows] = useState<[string, string][]>([]);
  const [loading, setLoading] = useState(true);
  useEffect(() => {
    bxrig(["status"])
      .then((j) => setRows(Object.entries(j.data ?? {}).map(([k, v]) => [k, typeof v === "string" ? v : JSON.stringify(v)] as [string, string])))
      .catch((e) => showToast({ title: "bxrig failed", message: String(e), style: Toast.Style.Failure }))
      .finally(() => setLoading(false));
  }, []);
  return (
    <List isLoading={loading}>
      {rows.map(([k, v]) => (
        <List.Item key={k} title={k} subtitle={v} actions={<ActionPanel><Action.CopyToClipboard content={v} /></ActionPanel>} />
      ))}
    </List>
  );
}
