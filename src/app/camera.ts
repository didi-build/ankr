// The live camera on Add (Didi, 2026-12-15: the viewfinder is real and its button takes the
// photo). The phone's back camera streams into the viewfinder; the shutter grabs a still, which
// then goes through the same preparation as a library photo (src/app/photo-prep.ts: resized,
// upright, no metadata). Nothing leaves the phone until Save.
//
// The stream runs only while the viewfinder shows and the app is in front, so the camera light
// goes off when the phone is put away. If the browser has no camera API, or the camera is refused
// or busy, the shutter falls back to the phone's own camera app (a file input with `capture`).
//
// Browser only (getUserMedia, ImageCapture, canvas). `cameraProblem` is pure and unit-tested.

import { useCallback, useEffect, useRef, useState } from "react";

export type CameraState =
  /** Not asked for yet, or stopped. */
  | { kind: "off" }
  | { kind: "starting" }
  | { kind: "live"; stream: MediaStream }
  /** The camera can't be used here; the shutter uses the phone's camera app instead. */
  | { kind: "unavailable"; reason: CameraProblem };

export type CameraProblem = "denied" | "busy" | "missing" | "unsupported";

/** What a failed getUserMedia means for the person (DOMException names, per the spec). */
export function cameraProblem(error: unknown): CameraProblem {
  const name = error instanceof Error ? error.name : "";
  if (name === "NotAllowedError" || name === "SecurityError") return "denied";
  if (name === "NotReadableError" || name === "AbortError") return "busy";
  if (name === "NotFoundError" || name === "OverconstrainedError") return "missing";
  return "unsupported";
}

/** The back camera, as sharp as the phone offers up to about 4K; no sound. */
const CONSTRAINTS: MediaStreamConstraints = {
  audio: false,
  video: {
    facingMode: { ideal: "environment" },
    width: { ideal: 3840 },
    height: { ideal: 2160 },
  },
};

function stop(stream: MediaStream | null): void {
  stream?.getTracks().forEach((track) => track.stop());
}

/**
 * The camera stream while `wanted` is true and the page is visible. `capture` returns a still of
 * the current frame as a JPEG blob (the photo is prepared after).
 */
export function useCamera(wanted: boolean): {
  state: CameraState;
  capture: () => Promise<Blob>;
} {
  const [state, setState] = useState<CameraState>({ kind: "off" });
  const [visible, setVisible] = useState(
    () => typeof document === "undefined" || document.visibilityState === "visible",
  );
  const stream = useRef<MediaStream | null>(null);

  useEffect(() => {
    const onVisibility = () => setVisible(document.visibilityState === "visible");
    document.addEventListener("visibilitychange", onVisibility);
    return () => document.removeEventListener("visibilitychange", onVisibility);
  }, []);

  useEffect(() => {
    if (!wanted || !visible) return;
    if (!navigator.mediaDevices?.getUserMedia) {
      setState({ kind: "unavailable", reason: "unsupported" });
      return;
    }
    let live = true;
    setState({ kind: "starting" });
    navigator.mediaDevices.getUserMedia(CONSTRAINTS).then(
      (s) => {
        if (!live) {
          stop(s);
          return;
        }
        stream.current = s;
        setState({ kind: "live", stream: s });
      },
      (error: unknown) => {
        if (live) setState({ kind: "unavailable", reason: cameraProblem(error) });
      },
    );
    return () => {
      live = false;
      stop(stream.current);
      stream.current = null;
      setState((current) =>
        current.kind === "unavailable" ? current : { kind: "off" },
      );
    };
  }, [wanted, visible]);

  const capture = useCallback(async (): Promise<Blob> => {
    const track = stream.current?.getVideoTracks()[0];
    if (!track) throw new Error("camera is not running");
    // A full-resolution still where the phone supports it (Chrome on Android does).
    if (typeof ImageCapture !== "undefined") {
      try {
        return await new ImageCapture(track).takePhoto();
      } catch {
        // Some cameras refuse a still while streaming: fall back to the current frame.
      }
    }
    return frameOf(track);
  }, []);

  return { state, capture };
}

/** The track's current frame as a JPEG, drawn from a throwaway video element. */
async function frameOf(track: MediaStreamTrack): Promise<Blob> {
  const video = document.createElement("video");
  video.muted = true;
  video.playsInline = true;
  video.srcObject = new MediaStream([track]);
  await video.play();
  const canvas = document.createElement("canvas");
  canvas.width = video.videoWidth;
  canvas.height = video.videoHeight;
  canvas.getContext("2d")!.drawImage(video, 0, 0);
  video.pause();
  video.srcObject = null;
  return new Promise((resolve, reject) =>
    canvas.toBlob(
      (blob) => (blob ? resolve(blob) : reject(new Error("no frame"))),
      "image/jpeg",
      0.92,
    ),
  );
}
