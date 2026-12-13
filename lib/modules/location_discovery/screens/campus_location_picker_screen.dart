import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import 'package:find_it/modules/location_discovery/services/location_service.dart';
import 'package:find_it/modules/location_discovery/services/nominatim_service.dart';
import 'package:find_it/modules/location_discovery/services/overpass_service.dart';
import 'package:find_it/modules/location_discovery/utils/campus_locations.dart';

/// Hasil pemilihan lokasi kampus dari Peta Interaktif
class CampusLocationResult {
  final String locationName;
  final double latitude;
  final double longitude;
  final String buildingName;

  const CampusLocationResult({
    required this.locationName,
    required this.latitude,
    required this.longitude,
    required this.buildingName,
  });
}

/// Layar Pemilih Lokasi Interaktif Kampus Unand ala Google Maps (FR-L01)
/// Fitur:
/// - Peta OpenStreetMap bersih tanpa label manual tambahan
/// - Pencarian gedung/lokasi via OpenStreetMap Nominatim API (dibatasi khusus wilayah Unand)
/// - Deteksi otomatis nama gedung/area via Nominatim Reverse Geocoding saat pin digeser di area Unand
/// - Peta tetap bebas digeser secara manual ke luar kawasan Unand
/// - Tombol GPS "Lokasi Saya" untuk langsung menyorot posisi pengguna
class CampusLocationPickerScreen extends StatefulWidget {
  final LatLng? initialCenter;
  final String? initialLocationName;

  const CampusLocationPickerScreen({
    super.key,
    this.initialCenter,
    this.initialLocationName,
  });

  @override
  State<CampusLocationPickerScreen> createState() =>
      _CampusLocationPickerScreenState();
}

class _CampusLocationPickerScreenState extends State<CampusLocationPickerScreen>
    with SingleTickerProviderStateMixin {
  static const Color _primaryGreen = Color(0xFF045436);

  final MapController _mapController = MapController();
  final LocationService _locationService = const LocationService();
  final NominatimService _nominatimService = const NominatimService();
  final OverpassService _overpassService = const OverpassService();
  final TextEditingController _searchController = TextEditingController();

  late LatLng _currentCenter;
  String _detectedBuilding = 'Mendeteksi lokasi...';
  bool _isWithinCampus = true;
  bool _isMapMoving = false;
  bool _isLocatingUser = false;
  bool _isReverseGeocoding = false;

  bool _isSearching = false;
  bool _showSearchOverlay = false;
  List<NominatimPlace> _searchResults = [];
  String? _searchStatusMessage;

  Timer? _moveDebounceTimer;
  Timer? _searchDebounceTimer;
  int _reverseRequestId = 0;
  int _searchRequestId = 0;

  @override
  void initState() {
    super.initState();
    _currentCenter = widget.initialCenter ??
        (widget.initialLocationName != null &&
                widget.initialLocationName!.trim().isNotEmpty
            ? CampusLocations.getCoordinates(widget.initialLocationName)
            : CampusLocations.unandCenter);

    _updateDetectedLocation(_currentCenter);
  }

  @override
  void dispose() {
    _moveDebounceTimer?.cancel();
    _searchDebounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _updateDetectedLocation(LatLng center) async {
    final withinUnand = NominatimService.isWithinUnandArea(center);
    final reqId = ++_reverseRequestId;

    if (!withinUnand) {
      setState(() {
        _currentCenter = center;
        _isWithinCampus = false;
        _isReverseGeocoding = false;
        _detectedBuilding = 'Di luar wilayah Universitas Andalas';
      });
      return;
    }

    setState(() {
      _currentCenter = center;
      _isWithinCampus = true;
      _isReverseGeocoding = true;
    });

    // 1. Cek poligon gedung/fasilitas tepat di bawah pin via Overpass API
    final overpassBuilding = await _overpassService.findBuildingAt(center);
    if (!mounted || reqId != _reverseRequestId) return;

    if (overpassBuilding != null) {
      setState(() {
        _isReverseGeocoding = false;
        _detectedBuilding = overpassBuilding.name;
      });
      return;
    }

    // 2. Fallback ke Nominatim Reverse Geocoding (mis. jalan/area terbuka)
    final place = await _nominatimService.reverseInUnand(center);
    if (!mounted || reqId != _reverseRequestId) return;

    setState(() {
      _isReverseGeocoding = false;
      _detectedBuilding =
          place?.name ?? CampusLocations.getNearestLandmark(center);
    });
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    if (!_isMapMoving) {
      setState(() => _isMapMoving = true);
    }

    _moveDebounceTimer?.cancel();
    _moveDebounceTimer = Timer(const Duration(milliseconds: 500), () {
      if (mounted) {
        setState(() => _isMapMoving = false);
        _updateDetectedLocation(camera.center);
      }
    });
  }

  void _moveToLocation(LatLng target, {String? locationName}) {
    _reverseRequestId++;
    _mapController.move(target, 17.5);
    final withinUnand = NominatimService.isWithinUnandArea(target);
    setState(() {
      _currentCenter = target;
      _isWithinCampus = withinUnand;
      _isReverseGeocoding = false;
      if (locationName != null) {
        _detectedBuilding = locationName;
      }
      _showSearchOverlay = false;
    });
    FocusScope.of(context).unfocus();
    if (locationName == null) {
      _updateDetectedLocation(target);
    }
  }

  Future<void> _detectCurrentGpsLocation() async {
    if (_isLocatingUser) return;
    setState(() => _isLocatingUser = true);

    final res = await _locationService.determinePosition();
    if (!mounted) return;
    setState(() => _isLocatingUser = false);

    if (res.isSuccess && res.position != null) {
      await _updateDetectedLocation(res.position!);
      _mapController.move(res.position!, 17.5);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'GPS terdeteksi di sekitar $_detectedBuilding',
            style: GoogleFonts.poppins(fontSize: 12),
          ),
          backgroundColor: _primaryGreen,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message, style: GoogleFonts.poppins(fontSize: 12)),
          backgroundColor: Colors.grey.shade800,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  void _onSearchChanged(String query) {
    _searchDebounceTimer?.cancel();
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      _searchRequestId++;
      setState(() {
        _isSearching = false;
        _searchResults = [];
        _searchStatusMessage = null;
        _showSearchOverlay = false;
      });
      return;
    }

    setState(() {
      _isSearching = true;
      _showSearchOverlay = true;
      _searchStatusMessage = null;
    });

    _searchDebounceTimer = Timer(const Duration(milliseconds: 450), () {
      _performNominatimSearch(trimmed);
    });
  }

  Future<void> _performNominatimSearch(String query) async {
    final reqId = ++_searchRequestId;
    final result = await _nominatimService.searchInUnand(query);
    if (!mounted || reqId != _searchRequestId) return;

    setState(() {
      _isSearching = false;
      _searchResults = result.places;
      _searchStatusMessage = result.message;
      _showSearchOverlay = true;
    });
  }

  void _confirmSelectedLocation() {
    final result = CampusLocationResult(
      locationName: _detectedBuilding,
      latitude: _currentCenter.latitude,
      longitude: _currentCenter.longitude,
      buildingName: _detectedBuilding,
    );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // 1. Interactive Campus Map (OpenStreetMap bersih tanpa label tambahan)
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentCenter,
              initialZoom: 17.0,
              minZoom: 13.5,
              maxZoom: 19.0,
              onPositionChanged: _onPositionChanged,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'id.ac.unand.find_it',
                maxZoom: 19,
              ),
            ],
          ),

          // 2. Google Maps-style Center Pin
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 38),
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 180),
                offset: _isMapMoving ? const Offset(0, -0.25) : Offset.zero,
                curve: Curves.easeOutCubic,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _primaryGreen,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(color: Colors.black26, blurRadius: 6),
                        ],
                      ),
                      child: Text(
                        _isMapMoving ? 'Lepas untuk memilih...' : 'Titik Lokasi',
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Icon(
                      Icons.location_on,
                      color: Color(0xFFC62828),
                      size: 44,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Pin Ground Target Dot
          Center(
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
          ),

          // 3. Top Floating Search Bar (Nominatim API khusus Universitas Andalas)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Material(
                        color: Colors.white,
                        elevation: 4,
                        shape: const CircleBorder(),
                        child: IconButton(
                          icon: const Icon(Icons.arrow_back, color: _primaryGreen),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Material(
                          elevation: 4,
                          borderRadius: BorderRadius.circular(24),
                          color: Colors.white,
                          child: TextField(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            textInputAction: TextInputAction.search,
                            onSubmitted: (value) {
                              _searchDebounceTimer?.cancel();
                              if (value.trim().isNotEmpty) {
                                _performNominatimSearch(value.trim());
                              }
                            },
                            decoration: InputDecoration(
                              hintText: 'Cari gedung di Unand (OSM)...',
                              hintStyle: GoogleFonts.poppins(fontSize: 12),
                              prefixIcon: const Icon(
                                Icons.search,
                                color: _primaryGreen,
                                size: 20,
                              ),
                              suffixIcon: _isSearching
                                  ? const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : (_searchController.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear, size: 18),
                                          onPressed: () {
                                            _searchController.clear();
                                            _onSearchChanged('');
                                          },
                                        )
                                      : null),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                                horizontal: 16,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Search Suggestions / Rejection Overlay
                  if (_showSearchOverlay)
                    Container(
                      margin: const EdgeInsets.only(top: 8, left: 48),
                      constraints: const BoxConstraints(maxHeight: 240),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: _isSearching
                          ? Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    'Mencari di area Universitas Andalas...',
                                    style: GoogleFonts.poppins(fontSize: 12),
                                  ),
                                ],
                              ),
                            )
                          : (_searchResults.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.location_off_outlined,
                                        color: Colors.orange.shade700,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          _searchStatusMessage ??
                                              'Lokasi tidak ditemukan di wilayah Universitas Andalas.',
                                          style: GoogleFonts.poppins(
                                            fontSize: 11.5,
                                            color: Colors.grey.shade800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.separated(
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  itemCount: _searchResults.length,
                                  separatorBuilder: (context, index) =>
                                      const Divider(
                                        height: 1,
                                        indent: 16,
                                        endIndent: 16,
                                      ),
                                  itemBuilder: (context, idx) {
                                    final place = _searchResults[idx];
                                    return ListTile(
                                      dense: true,
                                      leading: const Icon(
                                        Icons.place_outlined,
                                        color: _primaryGreen,
                                        size: 20,
                                      ),
                                      title: Text(
                                        place.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.poppins(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        place.displayName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GoogleFonts.poppins(
                                          fontSize: 10.5,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      onTap: () => _moveToLocation(
                                        place.coordinates,
                                        locationName: place.name,
                                      ),
                                    );
                                  },
                                )),
                    ),
                ],
              ),
            ),
          ),

          // 4. Floating Action Buttons (GPS & Center Campus)
          Positioned(
            right: 16,
            bottom: 220,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'picker-gps-btn',
                  backgroundColor: Colors.white,
                  foregroundColor: _primaryGreen,
                  tooltip: 'Lokasi Saya (GPS)',
                  onPressed: _detectCurrentGpsLocation,
                  child: _isLocatingUser
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'picker-center-campus',
                  backgroundColor: Colors.white,
                  foregroundColor: _primaryGreen,
                  tooltip: 'Pusat Kampus Unand',
                  onPressed: () {
                    _moveToLocation(
                      CampusLocations.unandCenter,
                      locationName: 'Universitas Andalas',
                    );
                  },
                  child: const Icon(Icons.school_outlined),
                ),
              ],
            ),
          ),

          // 5. Bottom Location Confirmation Sheet (Google Maps Style)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 16,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _isWithinCampus
                                ? const Color(0xFFECFDF5)
                                : Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            _isWithinCampus
                                ? Icons.apartment_rounded
                                : Icons.explore_outlined,
                            color: _isWithinCampus
                                ? _primaryGreen
                                : Colors.orange.shade800,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isWithinCampus
                                    ? 'Lokasi Terdeteksi (OpenStreetMap)'
                                    : 'Area Manual di Luar Kampus',
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  color: Colors.grey.shade600,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                _isReverseGeocoding
                                    ? 'Mencari nama lokasi...'
                                    : _detectedBuilding,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _isWithinCampus
                                      ? _primaryGreen
                                      : Colors.orange.shade900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Status Area & Koordinat GPS
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            _isWithinCampus
                                ? '✓ Di wilayah Universitas Andalas'
                                : '• Nominatim nonaktif di luar Unand',
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: _isWithinCampus
                                  ? _primaryGreen
                                  : Colors.orange.shade800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_currentCenter.latitude.toStringAsFixed(4)}, ${_currentCenter.longitude.toStringAsFixed(4)}',
                          style: GoogleFonts.poppins(
                            fontSize: 10,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Primary Confirmation Button
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: _primaryGreen,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _confirmSelectedLocation,
                        icon: const Icon(Icons.check_circle_outline, size: 20),
                        label: Text(
                          'Gunakan Lokasi Ini',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
