"""Lightweight centroid tracker and inspection rules for the PC demo."""

from dataclasses import dataclass
from math import hypot


@dataclass
class Track:
    track_id: int
    detection: object
    previous_x: int
    previous_y: int
    missed: int = 0
    counted: bool = False
    stationary_frames: int = 0


class InspectionTracker:
    def __init__(
        self,
        count_line_y=555,
        safe_left=315,
        safe_right=965,
        min_gap=145,
        tilt_limit=12.0,
        max_match_distance=110,
        max_missed=12,
        jam_frames=40,
    ):
        self.count_line_y = int(count_line_y)
        self.safe_left = int(safe_left)
        self.safe_right = int(safe_right)
        self.min_gap = float(min_gap)
        self.tilt_limit = float(tilt_limit)
        self.max_match_distance = float(max_match_distance)
        self.max_missed = int(max_missed)
        self.jam_frames = int(jam_frames)
        self.reset()

    def reset(self):
        self.tracks = {}
        self.next_id = 1
        self.total_count = 0
        self.shape_counts = {"rectangle": 0, "triangle": 0, "circle": 0}
        self.color_counts = {"red": 0, "green": 0, "blue": 0}
        self.seen_events = set()

    def _new_track(self, detection):
        track = Track(
            track_id=self.next_id,
            detection=detection,
            previous_x=detection.cx,
            previous_y=detection.cy,
        )
        self.tracks[self.next_id] = track
        self.next_id += 1

    def update(self, detections):
        unmatched_tracks = set(self.tracks)
        unmatched_detections = set(range(len(detections)))
        candidates = []
        for track_id, track in self.tracks.items():
            for index, detection in enumerate(detections):
                if (
                    track.detection.color != detection.color
                    or track.detection.shape != detection.shape
                ):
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
            track.previous_y = track.detection.cy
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
            self._new_track(detections[index])

        visible = [track for track in self.tracks.values() if track.missed == 0]
        for track in visible:
            if (
                not track.counted
                and track.previous_y < self.count_line_y <= track.detection.cy
            ):
                track.counted = True
                self.total_count += 1
                self.shape_counts[track.detection.shape] = (
                    self.shape_counts.get(track.detection.shape, 0) + 1
                )
                self.color_counts[track.detection.color] += 1

        events = self._events(visible)
        self.seen_events.update(events)
        return visible, events

    def _events(self, visible):
        events = set()
        for track in visible:
            detection = track.detection
            if detection.cx < self.safe_left:
                events.add("OUT_LEFT")
            if detection.cx > self.safe_right:
                events.add("OUT_RIGHT")
            if detection.shape in ("rectangle", "triangle") and detection.angle > self.tilt_limit:
                events.add("TILTED")
                events.add(f"TILTED_{detection.shape.upper()}")
            if track.stationary_frames >= self.jam_frames:
                events.add("JAM")

        for index, first in enumerate(visible):
            for second in visible[index + 1:]:
                distance = hypot(
                    first.detection.cx - second.detection.cx,
                    first.detection.cy - second.detection.cy,
                )
                if distance < self.min_gap:
                    events.add("TOO_CLOSE")
        return events
