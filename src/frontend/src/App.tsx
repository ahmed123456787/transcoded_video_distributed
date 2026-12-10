import React, { useState, useRef, type ChangeEvent } from "react";
import {
  UploadCloud,
  FileVideo,
  X,
  CheckCircle2,
  AlertCircle,
  Loader2,
  Download,
} from "lucide-react";
import axios from "axios";
import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

// same origin: nginx (prod) or the vite proxy (dev) forwards /api to the backend
const API_BASE = "/api";

type MediaInfo = {
  name?: string;
  container?: string;
  video_codec?: string;
  profile?: string;
  width?: number;
  height?: number;
  pix_fmt?: string;
  duration?: number;
  size?: number;
  bit_rate?: number;
};
type VideoOutput = {
  url: string;
  download_url: string;
  original?: MediaInfo | null;
  result?: MediaInfo | null;
};

const mb = (b?: number) => (b ? `${(b / 1024 / 1024).toFixed(1)} MB` : "–");

// rows of the before/after table: label + how to show one side
const ROWS: [string, (m: MediaInfo) => string][] = [
  // ffprobe names MOV and MP4 the same, so the upload's format comes from its file name
  ["Format", (m) => (m.name ? (m.name.split(".").pop() ?? "–").toUpperCase() : "MP4")],
  ["Video codec", (m) => (m.video_codec ? `${m.video_codec}${m.profile ? ` (${m.profile})` : ""}` : "–")],
  ["Resolution", (m) => (m.width ? `${m.width}×${m.height}` : "–")],
  ["Colour format", (m) => m.pix_fmt ?? "–"],
  ["Bitrate", (m) => (m.bit_rate ? `${(m.bit_rate / 1e6).toFixed(1)} Mbps` : "–")],
  ["Duration", (m) => (m.duration ? `${m.duration.toFixed(1)} s` : "–")],
  ["File size", (m) => mb(m.size)],
];

function Comparison({ before, after }: { before: MediaInfo; after: MediaInfo }) {
  const saved =
    before.size && after.size ? Math.round((1 - after.size / before.size) * 100) : null;
  return (
    <div className="mt-4 text-left">
      <h4 className="text-sm font-bold text-gray-800 mb-2">What transcoding changed</h4>
      <table className="w-full text-xs border border-gray-200 rounded-lg overflow-hidden bg-white">
        <thead className="bg-gray-100 text-gray-600">
          <tr>
            <th className="p-2 text-left"></th>
            <th className="p-2 text-left">Your upload</th>
            <th className="p-2 text-left">Result</th>
          </tr>
        </thead>
        <tbody>
          {ROWS.map(([label, show]) => {
            const a = show(before);
            const b = show(after);
            return (
              <tr key={label} className="border-t border-gray-100">
                <td className="p-2 font-semibold text-gray-600">{label}</td>
                <td className="p-2 text-gray-800">{a}</td>
                <td className={cn("p-2", a !== b ? "font-bold text-green-700" : "text-gray-800")}>{b}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
      {saved !== null && (
        <p className="mt-2 text-xs text-gray-600">
          {saved > 0
            ? `${saved}% smaller, and now plays in every browser (H.264 · MP4 · fast start).`
            : `${-saved}% larger: the upload was already very compressed; the result is now in a format every browser plays (H.264 · MP4 · fast start).`}
        </p>
      )}
    </div>
  );
}

// polls the API until the merged video is in S3
async function waitForOutput(jobId: string): Promise<VideoOutput> {
  // shortcut: a failed job is only noticed by this 20 min timeout; add a job status if that matters
  for (let i = 0; i < 240; i++) {
    await new Promise((resolve) => setTimeout(resolve, 5000));
    const { data } = await axios.get(`${API_BASE}/jobs/${jobId}/output`);
    if (data.data.status === "completed") return data.data;
  }
  throw new Error("Transcoding is taking longer than 20 minutes.");
}

function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

type UploadStatus =
  | "idle"
  | "getting_url"
  | "uploading"
  | "processing"
  | "transcoding"
  | "success"
  | "error";

export default function VideoUploader() {
  const [file, setFile] = useState<File | null>(null);
  const [status, setStatus] = useState<UploadStatus>("idle");
  const [progress, setProgress] = useState(0);
  const [errorMessage, setErrorMessage] = useState("");
  const [output, setOutput] = useState<VideoOutput | null>(null);
  const fileInputRef = useRef<HTMLInputElement>(null);

  const handleFileChange = (e: ChangeEvent<HTMLInputElement>) => {
    if (e.target.files && e.target.files[0]) {
      const selectedFile = e.target.files[0];
      if (!selectedFile.type.startsWith("video/")) {
        setErrorMessage("Please upload a valid video file (MP4, MOV, etc).");
        return;
      }
      setFile(selectedFile);
      setErrorMessage("");
      setStatus("idle");
    }
  };

  const handleDrop = (e: React.DragEvent) => {
    e.preventDefault();
    if (e.dataTransfer.files && e.dataTransfer.files[0]) {
      const selectedFile = e.dataTransfer.files[0];
      if (!selectedFile.type.startsWith("video/")) {
        setErrorMessage("Please upload a valid video file.");
        return;
      }
      setFile(selectedFile);
      setErrorMessage("");
      setStatus("idle");
    }
  };

  const handleUpload = async () => {
    if (!file) return;

    try {
      setStatus("getting_url");

      const { data } = await axios.post(`${API_BASE}/video-signedUrl`, {
        filename: file.name,
      });
      // the API wraps payloads as { success, message, data: {...} }
      const { video_id, upload_url } = data.data;

      // URL is now correct from backend, no need to replace
      console.log("Upload URL:", upload_url);

      setStatus("uploading");

      // Step 2: Upload file straight to S3 using the presigned URL
      await axios.put(upload_url, file, {
        headers: { "Content-Type": file.type },
        onUploadProgress: (progressEvent) => {
          const total = progressEvent.total || file.size;
          const percentage = Math.round((progressEvent.loaded / total) * 100);
          setProgress(percentage);
        },
      });

      setStatus("processing");

      // Step 3: Start transcoding job
      const { data: launched } = await axios.post(`${API_BASE}/job-launch?video_id=${video_id}`);

      setStatus("transcoding");
      setOutput(await waitForOutput(launched.data.job_id));
      setStatus("success");
    } catch (error) {
      console.error("Upload error:", error);
      setStatus("error");
      const serverMessage = axios.isAxiosError(error)
        ? error.response?.data?.message
        : (error as Error)?.message;
      setErrorMessage(serverMessage || "Upload failed. Please try again.");
    }
  };

  const removeFile = () => {
    setFile(null);
    setStatus("idle");
    setProgress(0);
    setErrorMessage("");
    setOutput(null);
    if (fileInputRef.current) fileInputRef.current.value = "";
  };

  return (
    <div className="min-h-screen bg-gray-50 flex items-center justify-center p-4 font-sans">
      <div className="w-full max-w-md bg-white rounded-2xl shadow-xl overflow-hidden border border-gray-100">
        <div className="bg-slate-900 p-6 text-white">
          <h2 className="text-xl font-bold flex items-center gap-2">
            <UploadCloud className="text-blue-400" />
            Upload Video
          </h2>
          <p className="text-slate-400 text-sm mt-1">
            Optimized for Netflix-style transcoding testing
          </p>
        </div>

        <div className="p-8">
          {!file && status === "idle" && (
            <div
              onDragOver={(e) => e.preventDefault()}
              onDrop={handleDrop}
              onClick={() => fileInputRef.current?.click()}
              className="border-2 border-dashed border-gray-300 rounded-xl p-10 flex flex-col items-center justify-center text-center cursor-pointer hover:bg-blue-50 hover:border-blue-400 transition-all group"
            >
              <div className="w-16 h-16 bg-blue-100 text-blue-600 rounded-full flex items-center justify-center mb-4 group-hover:scale-110 transition-transform">
                <UploadCloud size={32} />
              </div>
              <h3 className="font-semibold text-gray-700">
                Click or drag video
              </h3>
              <p className="text-sm text-gray-400 mt-2">
                MP4, MOV, AVI (Max 2GB)
              </p>
            </div>
          )}

          {file && (
            <div className="mb-6">
              <div className="flex items-center gap-4 bg-gray-50 p-4 rounded-lg border border-gray-200">
                <div className="w-12 h-12 bg-indigo-100 text-indigo-600 rounded-lg flex items-center justify-center shrink-0">
                  <FileVideo size={24} />
                </div>
                <div className="flex-1 min-w-0">
                  <p className="text-sm font-medium text-gray-900 truncate">
                    {file.name}
                  </p>
                  <p className="text-xs text-gray-500">
                    {(file.size / (1024 * 1024)).toFixed(2)} MB
                  </p>
                </div>
                {status === "idle" && (
                  <button
                    onClick={removeFile}
                    className="text-gray-400 hover:text-red-500 transition-colors"
                  >
                    <X size={20} />
                  </button>
                )}
              </div>
            </div>
          )}

          {(status === "uploading" || status === "processing" || status === "transcoding") && (
            <div className="mb-6">
              <div className="flex justify-between text-xs font-semibold uppercase tracking-wider text-gray-500 mb-2">
                <span>
                  {status === "uploading"
                    ? "Uploading to S3..."
                    : status === "processing"
                      ? "Starting Job..."
                      : "Transcoding..."}
                </span>
                <span>
                  {status === "uploading" ? `${progress}%` : "Please Wait"}
                </span>
              </div>
              <div className="w-full bg-gray-200 rounded-full h-2 overflow-hidden">
                <div
                  className={cn(
                    "h-full rounded-full transition-all duration-300 ease-out",
                    status !== "uploading"
                      ? "w-full bg-indigo-500 animate-pulse"
                      : "bg-blue-600"
                  )}
                  style={{
                    width: status !== "uploading" ? "100%" : `${progress}%`,
                  }}
                />
              </div>
            </div>
          )}

          {errorMessage && (
            <div className="mb-6 p-4 bg-red-50 text-red-700 rounded-lg flex items-center gap-3 text-sm">
              <AlertCircle size={18} />
              {errorMessage}
            </div>
          )}

          {status === "success" && (
            <div className="mb-6 p-6 bg-green-50 rounded-xl border border-green-100 text-center">
              <div className="w-16 h-16 bg-green-100 text-green-600 rounded-full flex items-center justify-center mx-auto mb-3">
                <CheckCircle2 size={32} />
              </div>
              <h3 className="text-lg font-bold text-green-800">Video Ready!</h3>
              {output && (
                <>
                  <video
                    controls
                    src={output.url}
                    className="w-full rounded-lg mt-4 bg-black"
                  />
                  {output.original && output.result && (
                    <Comparison before={output.original} after={output.result} />
                  )}
                  <a
                    href={output.download_url}
                    className="mt-4 w-full py-3 px-4 bg-green-600 hover:bg-green-700 text-white font-bold rounded-lg flex items-center justify-center gap-2 transition-colors"
                  >
                    <Download size={18} /> Download
                  </a>
                </>
              )}
            </div>
          )}

          <div className="mt-2">
            {status === "idle" && file && (
              <button
                onClick={handleUpload}
                className="w-full py-3 px-4 bg-blue-600 hover:bg-blue-700 text-white font-bold rounded-lg shadow-lg hover:shadow-xl transition-all transform hover:-translate-y-0.5"
              >
                Start Upload
              </button>
            )}

            {status === "getting_url" && (
              <button
                disabled
                className="w-full py-3 px-4 bg-gray-100 text-gray-400 font-bold rounded-lg cursor-not-allowed flex items-center justify-center gap-2"
              >
                <Loader2 className="animate-spin" size={18} /> Getting URL...
              </button>
            )}

            {status === "success" && (
              <button
                onClick={removeFile}
                className="w-full py-3 px-4 bg-white border border-gray-300 text-gray-700 font-bold rounded-lg hover:bg-gray-50 transition-colors"
              >
                Upload Another
              </button>
            )}
          </div>
        </div>

        <input
          type="file"
          ref={fileInputRef}
          onChange={handleFileChange}
          accept="video/*"
          className="hidden"
        />
      </div>
    </div>
  );
}
