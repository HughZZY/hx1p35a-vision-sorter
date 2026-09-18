"""Lightweight centroid tracker and inspection rules for the PC demo."""

from dataclasses import dataclass, field
from math import hypot


EVENT_NAMES = (
    "OUT_LEFT",
    "OUT_RIGHT",
    "TOO_CLOSE",
    "TILTED",
    "TILTED_RECTANGLE",
    "TILTED_TRIANGLE",
    "JAM",
    "MERGED",
)


@dataclass
class StreakGate:
    """Confirm a state after N hits in a row and drop it after M misses.

    Keeps single-frame noise from flickering the OSD and the alarm outputs.
    """

    on_frames: int = 3
    off_frames: int = 3
    hits: int = 0
    misses: int = 0
    active: bool = False

    def update(self, present):
        if present:
            self.hits += 1
            self.misses = 0
            if self.hits >= max(1, self.on_frames):
                self.active = True
        else:
            self.misses += 1
            self.hits = 0
            if self.misses >= max(1, self.off_frames):
                self.active = False
        return self.active


@dataclass
class Track:
    track_id: int
    detection: object
    previous_x: int
    previous_y: int
    missed: int = 0
    counted: bool = False
    stationary_frames: int = 0
    gates: dict = field(default_factory=dict)
    warnings: set = field(default_factory=set)
    shape_votes: dict = field(default_factory=dict)
    stable_shape: str = "unknown"

    def gate(self, name, on_frames, off_frames):
        if name not in self.gates:
            self.gates[name] = StreakGate(on_frames, off_frames)
        return self.gates[name]


def edge_gap(first, second):
    """Shortest distance between two bounding boxes, 0 when they overlap."""
    dx = max(0.0, max(first.x - (second.x + second.w), second.x - (first.x + first.w)))
    dy = max(0.0, max(first.y - (second.y + second.h), second.y - (first.y + first.h)))
    return hypot(dx, dy)


class InspectionTracker:
    def __init__(
        self,
        count_line_y=555,
        safe_left=315,
        safe_right=965,
        edge_margin=0,
        min_gap=40,
        tilt_limit=12.0,
        max_match_distance=110,
        max_missed=12,
        jam_frames=40,
        event_on_frames=3,
        event_off_frames=3,
        max_tracks=4,
    ):
        self.count_line_y = int(count_line_y)
        self.safe_left = int(safe_left)
        self.safe_right = int(safe_right)
        self.edge_margin = int(edge_margin)
        self.min_gap = float(min_gap)
        self.tilt_limit = float(tilt_limit)
        self.max_match_distance = float(max_match_distance)
        self.max_missed = int(max_missed)
        self.jam_frames = int(jam_frames)
        self.event_on_frames = int(event_on_frames)
        self.event_off_frames = int(event_off_frames)
        self.max_tracks = int(max_tracks)
        self.reset()

    def reset(self):
        self.tracks = {}
        self.next_id = 1
        self.total_count = 0
        self.shape_counts = {"rectangle": 0, "triangle": 0, "circle": 0}
        self.color_counts = {"red": 0, "green": 0, "blue": 0, "gray": 0}
        self.seen_events = set()

    def _new_track(self, detection):
        track = Track(
            track_id=self.next_id,
            detection=detection,
            previous_x=detection.cx,
            # Previous top edge; counting waits for the entire box to cross.
            previous_y=detection.y,
        )
        track.stable_shape = detection.shape
        if detection.shape in ("rectangle", "triangle", "circle"):
            track.shape_votes[detection.shape] = 1
        self.tracks[self.next_id] = track
        self.next_id += 1

    def update(self, detections):
        unmatched_tracks = set(self.tracks)
        unmatched_detections = set(range(len(detections)))
        candidates = []
        for track_id, track in self.tracks.items():
            for index, detection in enumerate(detections):
                # Match the signals available to a small RTL tracker. Shape
                # may flicker under occlusion and must not create a new ID.
                if track.detection.color != detection.color:
                    continue
                distance = hypot(
                    track.detection.cx - detection.cx,
                    track.detection.cy - detection.cy,
                )
                if distance <= self.max_match_distance:
                    candidates.append((distance, track_id, index))

        for _, track_id, index in sorted(candidates):
            if track_id not in unmatched_tracks or index not in unmatched_detections:
                continue
            track = self.tracks[track_id]
            detection = detections[index]
            movement = hypot(
                detection.cx - track.detection.cx,
                detection.cy - track.detection.cy,
            )
            track.previous_x = track.detection.cx
            track.previous_y = track.detection.y
            if detection.shape in ("rectangle", "triangle", "circle"):
                track.shape_votes[detection.shape] = track.shape_votes.get(detection.shape, 0) + 1
                best_shape, best_votes = max(track.shape_votes.items(), key=lambda item: item[1])
                # Require two agreeing frames before changing a label.  This
                # is a saturating vote counter in the intended RTL tracker.
                if best_votes >= 2 or track.stable_shape == "unknown":
                    track.stable_shape = best_shape
            if track.stable_shape in ("rectangle", "triangle", "circle"):
                detection.shape = track.stable_shape
            track.detection = detection
            track.missed = 0
            track.stationary_frames = track.stationary_frames + 1 if movement < 1.5 else 0
            unmatched_tracks.remove(track_id)
            unmatched_detections.remove(index)

        for track_id in unmatched_tracks:
            self.tracks[track_id].missed += 1
        for track_id in list(self.tracks):
            if self.tracks[track_id].missed > self.max_missed:
                del self.tracks[track_id]
        for index in unmatched_detections:
            if len(self.tracks) < self.max_tracks:
                self._new_track(detections[index])

        visible = [track for track in self.tracks.values() if track.missed == 0]
        for track in visible:
            if (
                not track.counted
                and track.previous_y < self.count_line_y <= track.detection.y
            ):
                track.counted = True
                self.total_count += 1
                if track.detection.shape in self.shape_counts:
                    self.shape_counts[track.detection.shape] = (
                        self.shape_counts.get(track.detection.shape, 0) + 1
                    )
                self.color_counts[track.detection.color] += 1

        events = self._events(visible)
        self.seen_events.update(events)
        return visible, events

    def _events(self, visible):
        raw = {track.track_id: set() for track in visible}
        for track in visible:
            detection = track.detection
            left_limit = self.safe_left + self.edge_margin
            right_limit = self.safe_right - self.edge_margin
            if detection.x < left_limit:
                raw[track.track_id].add("OUT_LEFT")
            if detection.x + detection.w > right_limit:
                raw[track.track_id].add("OUT_RIGHT")
            if detection.shape in ("rectangle", "triangle") and detection.angle > self.tilt_limit:
                raw[track.track_id].add("TILTED")
                raw[track.track_id].add(f"TILTED_{detection.shape.upper()}")
            if track.stationary_frames >= self.jam_frames:
                raw[track.track_id].add("JAM")
            if getattr(detection, "merged", False):
                raw[track.track_id].add("MERGED")

        for index, first in enumerate(visible):
            for second in visible[index + 1:]:
                gap = edge_gap(first.detection, second.detection)
                if 0 < gap < self.min_gap:
                    raw[first.track_id].add("TOO_CLOSE")
                    raw[second.track_id].add("TOO_CLOSE")

        events = set()
        for track in visible:
            track.warnings = {
                name
                for name in EVENT_NAMES
                if track.gate(
                    name, self.event_on_frames, self.event_off_frames
                ).update(name in raw[track.track_id])
            }
            events |= track.warnings
        return events
