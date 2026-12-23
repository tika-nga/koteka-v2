import 'dart:io';
import 'package:flutter/material.dart';

/// Shared gallery for the publication preview and the public listing.
class KotekaPhotoGallery extends StatefulWidget {
  final List<String> sources;
  final bool local;
  final double height;

  const KotekaPhotoGallery({
    super.key,
    required this.sources,
    this.local = false,
    this.height = 260,
  });

  @override
  State<KotekaPhotoGallery> createState() => _KotekaPhotoGalleryState();
}

class _KotekaPhotoGalleryState extends State<KotekaPhotoGallery> {
  final PageController _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _placeholder() => const Center(
    child: Icon(Icons.image_not_supported_outlined, color: Colors.white70, size: 48),
  );

  Widget _photo(String source) => widget.local
      ? Image.file(File(source), fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _placeholder())
      : Image.network(source, fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _placeholder());

  void _move(int delta) {
    final target = _page + delta;
    if (target < 0 || target >= widget.sources.length) return;
    _controller.animateToPage(target,
        duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.sources.length;
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: ColoredBox(
        color: Colors.black,
        child: count == 0
            ? _placeholder()
            : Stack(
                alignment: Alignment.center,
                children: [
                  PageView.builder(
                    controller: _controller,
                    itemCount: count,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemBuilder: (_, index) => _photo(widget.sources[index]),
                  ),
                  if (count > 1) ...[
                    Positioned(
                      left: 4,
                      child: IconButton.filledTonal(
                        tooltip: 'Photo précédente',
                        onPressed: _page == 0 ? null : () => _move(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                    ),
                    Positioned(
                      right: 4,
                      child: IconButton.filledTonal(
                        tooltip: 'Photo suivante',
                        onPressed: _page >= count - 1 ? null : () => _move(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ),
                    Positioned(
                      bottom: 8,
                      right: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black87,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          child: Text('${_page + 1}/$count',
                              style: const TextStyle(color: Colors.white)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
