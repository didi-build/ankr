// Rhythm's stroke icons: 24px grid, round caps and joins, drawn in currentColor unless a stroke is
// given. Every icon is decorative (aria-hidden); the button around it carries the label.
import type { ReactNode } from "react";

type IconProps = {
  size?: number;
  strokeWidth?: number;
  stroke?: string;
};

function Svg({
  size = 24,
  strokeWidth = 2,
  stroke = "currentColor",
  children,
}: IconProps & { children: ReactNode }) {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill="none"
      stroke={stroke}
      strokeWidth={strokeWidth}
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
    >
      {children}
    </svg>
  );
}

/** Today tab: a rail with two entries. */
export function TodayIcon(p: IconProps) {
  return (
    <Svg {...p}>
      <path d="M6 3v18" />
      <circle cx="6" cy="7" r="2" fill="currentColor" />
      <circle cx="6" cy="16" r="2" fill="currentColor" />
      <path d="M11 7h9M11 16h6" />
    </Svg>
  );
}

export function PlusIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.4} {...p}>
      <path d="M12 5v14M5 12h14" />
    </Svg>
  );
}

/** Days tab: a calendar. */
export function DaysIcon(p: IconProps) {
  return (
    <Svg {...p}>
      <rect x="3.5" y="5" width="17" height="15" rx="3" />
      <path d="M3.5 10h17M8 3v4M16 3v4" />
    </Svg>
  );
}

export function SlidersIcon(p: IconProps) {
  return (
    <Svg {...p}>
      <path d="M4 7h10M18 7h2M4 17h4M12 17h8" />
      <circle cx="16" cy="7" r="2" />
      <circle cx="10" cy="17" r="2" />
    </Svg>
  );
}

export function CameraIcon(p: IconProps) {
  return (
    <Svg {...p}>
      <path d="M3 8.5A2.5 2.5 0 0 1 5.5 6h1.8l1.4-2h6.6l1.4 2h1.8A2.5 2.5 0 0 1 21 8.5v9a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5z" />
      <circle cx="12" cy="13" r="3.6" />
    </Svg>
  );
}

export function LibraryIcon(p: IconProps) {
  return (
    <Svg {...p}>
      <rect x="3" y="3" width="18" height="18" rx="4" />
      <circle cx="9" cy="9" r="1.8" />
      <path d="M21 15l-4.5-4.5L6 21" />
    </Svg>
  );
}

export function RetakeIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.4} {...p}>
      <path d="M3 12a9 9 0 0 1 15.5-6.2L21 8" />
      <path d="M21 3v5h-5" />
      <path d="M21 12a9 9 0 0 1-15.5 6.2L3 16" />
      <path d="M3 21v-5h5" />
    </Svg>
  );
}

export function LinkIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.4} {...p}>
      <path d="M10 14a4 4 0 0 0 5.66 0l3-3a4 4 0 0 0-5.66-5.66l-1 1M14 10a4 4 0 0 0-5.66 0l-3 3a4 4 0 0 0 5.66 5.66l1-1" />
    </Svg>
  );
}

export function CheckIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.6} {...p}>
      <path className="r-check-path" d="M5 12.5l4.5 4.5L19 7.5" />
    </Svg>
  );
}

export function ChevronDownIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.2} {...p}>
      <path d="M6 9l6 6 6-6" />
    </Svg>
  );
}

export function ChevronLeftIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.4} {...p}>
      <path d="M15 5l-7 7 7 7" />
    </Svg>
  );
}

export function ChevronRightIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.4} {...p}>
      <path d="M9 5l7 7-7 7" />
    </Svg>
  );
}

export function BackIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.4} {...p}>
      <path d="M15 6l-6 6 6 6" />
    </Svg>
  );
}

export function SunriseIcon(p: IconProps) {
  return (
    <Svg strokeWidth={1.8} {...p}>
      <path d="M4 17h16M7 17a5 5 0 0 1 10 0M12 7V4M5.6 10.6 3.5 8.5M18.4 10.6l2.1-2.1" />
    </Svg>
  );
}

export function FingerprintIcon(p: IconProps) {
  return (
    <Svg strokeWidth={1.7} {...p}>
      <path d="M12 11v3.5a6 6 0 0 1-1.2 3.6M8.5 9.6A4 4 0 0 1 16 11v2.5M5.6 8A7.5 7.5 0 0 1 19.5 11v1.5M7.8 19.2A9 9 0 0 0 9.5 14v-3a2.5 2.5 0 0 1 5 0v2.5a10 10 0 0 1-.6 3.5M16 18.5c.3-.8.6-1.8.7-2.8" />
    </Svg>
  );
}

/** An info circle, for a quiet note such as a missing permission. */
export function InfoIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.4} {...p}>
      <circle cx="12" cy="12" r="9" />
      <path d="M12 8v5M12 16.5v.5" />
    </Svg>
  );
}

/** A bin, for Delete account. */
export function TrashIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.2} {...p}>
      <path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3" />
    </Svg>
  );
}

/** A pencil, for Edit on an opened log. */
export function PencilIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.2} {...p}>
      <path d="M4 20h4L19 9l-4-4L4 16z" />
    </Svg>
  );
}

/** A fork and knife, for Log food while a get-ready list runs. */
export function FoodIcon(p: IconProps) {
  return (
    <Svg strokeWidth={2.2} {...p}>
      <path d="M7 3v7a2.5 2.5 0 0 0 5 0V3M9.5 3v18M17 3c-2 1.5-2.5 4-2.5 7H17v11" />
    </Svg>
  );
}
