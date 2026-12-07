import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/skill.dart';
import '../services/skill_parser.dart';
import 'theme.dart';

/// Loads a thumbnail. Replaceable so screenshot tests can serve local files.
ImageProvider Function(String url) thumbnailImage = NetworkImage.new;

/// Opens a video at its start time (the YouTube app on phones).
Future<void> openVideo(VideoRef v) =>
    launchUrl(Uri.parse(v.playUrl), mode: LaunchMode.externalApplication);

/// The videos of a step: the first one large, the rest as compact rows.
class VideoList extends StatelessWidget {
  final List<VideoRef> videos;
  final Color accent;

  const VideoList({super.key, required this.videos, required this.accent});

  @override
  Widget build(BuildContext context) {
    if (videos.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      VideoCard(video: videos.first, accent: accent),
      for (final v in videos.skip(1)) ...[
        const SizedBox(height: 10),
        VideoCard(video: v, accent: accent, compact: true),
      ],
      const SizedBox(height: 18),
    ]);
  }
}

/// Thumbnail + caption + time range. Tapping opens the clip.
class VideoCard extends StatelessWidget {
  final VideoRef video;
  final Color accent;
  final bool compact;

  const VideoCard(
      {super.key,
      required this.video,
      required this.accent,
      this.compact = false});

  @override
  Widget build(BuildContext context) {
    final range = video.rangeLabel;
    final thumb = _Thumb(video: video, accent: accent, small: compact);
    final caption = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(video.caption,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
                fontWeight: FontWeight.w800, fontSize: 15, color: C.ink)),
        const SizedBox(height: 3),
        Row(children: [
          Icon(Icons.play_circle_outline_rounded,
              size: 15, color: shade(accent, 0.15)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              [
                if (range.isNotEmpty) range,
                video.youtubeId != null ? 'YouTube' : Uri.parse(video.url).host,
              ].join(' · '),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: C.inkSoft, fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ]),
      ],
    );

    return Semantics(
      button: true,
      label: 'Play video: ${video.caption}${range.isEmpty ? '' : ', $range'}',
      excludeSemantics: true,
      child: Material(
        color: C.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: C.line, width: 2),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            openVideo(video);
          },
          child: compact
              ? Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(children: [
                    SizedBox(width: 112, child: thumb),
                    const SizedBox(width: 12),
                    Expanded(child: caption),
                  ]),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  thumb,
                  Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                      child: caption),
                ]),
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  final VideoRef video;
  final Color accent;
  final bool small;

  const _Thumb({required this.video, required this.accent, required this.small});

  @override
  Widget build(BuildContext context) {
    final url = video.thumbnailUrl;
    final placeholder = Container(
      color: tint(accent, 0.8),
      alignment: Alignment.center,
      child: Icon(Icons.smart_display_rounded,
          color: shade(accent, 0.1), size: small ? 28 : 44),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(small ? 10 : 0),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(fit: StackFit.expand, children: [
          if (url == null)
            placeholder
          else
            Image(
                image: thumbnailImage(url),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
                frameBuilder: (_, child, frame, sync) =>
                    frame == null && !sync ? placeholder : child),
          Center(
            child: Container(
              width: small ? 34 : 56,
              height: small ? 34 : 56,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.play_arrow_rounded,
                  color: Colors.white, size: small ? 24 : 38),
            ),
          ),
          if (video.start != null && video.start! > Duration.zero)
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(formatClock(video.start!),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        fontFeatures: [FontFeature.tabularFigures()])),
              ),
            ),
        ]),
      ),
    );
  }
}

// ── Metric input ─────────────────────────────────────────────────────────────

/// Parses what the learner typed for [m]. Durations accept "1:45", "1:02:03",
/// "1m45s", or a plain number of minutes ("45"); the result is in seconds.
double? parseMetricInput(Metric m, String text) {
  final t = text.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  if (m.type == MetricType.duration) {
    final minutes = double.tryParse(t);
    if (minutes != null) return minutes < 0 ? null : (minutes * 60).roundToDouble();
    return SkillParser.parseClock(t)?.inSeconds.toDouble();
  }
  return double.tryParse(t);
}

String metricInputText(Metric m, double v) => m.type == MetricType.duration
    ? formatClock(Duration(seconds: v.round()))
    : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

/// A labelled text field for one metric, with the last value as a hint.
class MetricField extends StatelessWidget {
  final Metric metric;
  final TextEditingController controller;
  final double? last;
  final Color accent;

  const MetricField({
    super.key,
    required this.metric,
    required this.controller,
    required this.accent,
    this.last,
  });

  @override
  Widget build(BuildContext context) {
    final isDur = metric.type == MetricType.duration;
    return TextFormField(
      controller: controller,
      keyboardType: isDur
          ? TextInputType.datetime
          : const TextInputType.numberWithOptions(decimal: true),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (v) => v == null || v.trim().isEmpty
          ? null
          : parseMetricInput(metric, v) == null
              ? (isDur ? 'Use m:ss (1:45) or minutes (45)' : 'Enter a number')
              : null,
      decoration: InputDecoration(
        labelText: metric.label,
        hintText: isDur ? 'm:ss or minutes' : null,
        suffixText: isDur ? null : metric.unit,
        helperText: last == null ? null : 'Last time: ${metric.format(last!)}',
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: accent, width: 2),
        ),
      ),
    );
  }
}
