import "../rhythm-base/rhythm.css";
import "./PhotoStack.css";
import { photoLook, type Photo } from "./photo.js";

export type PhotoStackProps = {
  /** The entry's photos, first photo on top. */
  photos: Photo[];
  /** Width and height in pixels: 52 on a timeline card, 34 on a Days strip. */
  size?: number;
  /** The smaller look used on Days (tighter corners, smaller count badge). */
  small?: boolean;
  /** Shows how many photos when there is more than one. */
  showCount?: boolean;
};

/**
 * An entry's photos as a stack: the first photo on top, up to two tilted layers behind it, and a
 * count badge when there is more than one. Depth replaces any "2 photos" text.
 */
export function PhotoStack({
  photos,
  size = 52,
  small = false,
  showCount = true,
}: PhotoStackProps) {
  const count = photos.length;
  const [front, second, third] = photos;
  const layer = (photo: Photo, extra: string) => {
    const look = photoLook(photo);
    return <div className={`${look.className} ${extra}`.trim()} style={look.style} />;
  };
  return (
    <div
      className={`r-stk${small ? " r-stk--small" : ""}`}
      style={{ width: size, height: size }}
      aria-hidden="true"
    >
      {third !== undefined && layer(third, "r-stk-b2")}
      {second !== undefined && layer(second, "r-stk-b1")}
      {front !== undefined && layer(front, "")}
      {showCount && count > 1 && <span className="r-badge r-tn">{count}</span>}
    </div>
  );
}
