// Hold a systemd sleep inhibitor while a pi agent run is active, so the idle
// suspend in hypridle waits for the agent instead of cutting it off. Closing
// the lid still suspends: logind ignores inhibitors for the lid switch.
import { type ChildProcess, spawn } from "node:child_process";

export default function (pi: any) {
  let inhibitor: ChildProcess | undefined;

  const acquire = () => {
    if (inhibitor) return;
    // `tail --pid` exits when pi does, so a crashed pi never leaks the lock.
    const child = spawn(
      "systemd-inhibit",
      [
        "--what=sleep",
        "--who=pi",
        `--why=pi agent running in ${process.cwd()}`,
        "--mode=block",
        "tail",
        `--pid=${process.pid}`,
        "-f",
        "/dev/null",
      ],
      { stdio: "ignore" },
    );
    child.on("error", () => {});
    child.on("exit", () => {
      if (inhibitor === child) inhibitor = undefined;
    });
    inhibitor = child;
  };

  const release = () => {
    inhibitor?.kill();
    inhibitor = undefined;
  };

  pi.on("agent_start", async () => acquire());
  pi.on("agent_settled", async () => release());
  pi.on("session_shutdown", async () => release());
}
