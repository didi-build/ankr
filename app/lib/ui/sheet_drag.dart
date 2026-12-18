// When letting go of a sheet that is being dragged down closes it (the web's sheet-drag.ts). Shared
// by the Account sheet and the day sheet on Looking back.

/// A downward drag past this closes; shorter drags spring back.
const closeDragPx = 110.0;

/// A flick faster than this (px per ms, down) closes, however short.
const closeFlickPxPerMs = 0.5;

/// Whether letting go closes the sheet: [distance] px dragged down, moving at [speed] px per ms.
bool closesOnRelease(double distance, double speed) =>
    distance > 0 && (distance > closeDragPx || speed > closeFlickPxPerMs);
