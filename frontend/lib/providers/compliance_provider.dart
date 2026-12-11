import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/constants.dart';
import '../core/storage_service.dart';
import '../models/models.dart';

/// Compliance Provider managing Rule Engine, Blockchain Ledger commit, and Legal Notice creation
class ComplianceProvider extends ChangeNotifier {
  final ApiClient _apiClient;
  final StorageService _storage;

  InspectionRecord? _currentInspection;
  List<InspectionRecord> _inspectionHistory = [];
  List<Map<String, dynamic>> _statutoryRules = [];
  bool _isEvaluating = false;
  bool _isCommittingBlockchain = false;
  String? _statusMessage;

  // Real-time Nodal Scrutiny Metrics
  int _nodalWaitingCount = 0;
  int _nodalAcceptedCount = 0;
  int _nodalDeniedCount = 0;
  int _nodalTotalCount = 0;
  bool _isLoadingNodalMetrics = false;

  // Citizen Verified Reports
  List<InspectionRecord> _citizenVerifiedReports = [];
  bool _isLoadingCitizenReports = false;

  ComplianceProvider(this._apiClient, this._storage) {
    _loadHistory();
    fetchStatutoryRules();
    fetchNodalMetrics();
    fetchCitizenVerifiedReports();
  }

  InspectionRecord? get currentInspection => _currentInspection;
  List<InspectionRecord> get inspectionHistory => _inspectionHistory;
  List<Map<String, dynamic>> get statutoryRules => _statutoryRules;
  bool get isEvaluating => _isEvaluating;
  bool get isCommittingBlockchain => _isCommittingBlockchain;
  String? get statusMessage => _statusMessage;

  int get nodalWaitingCount => _nodalWaitingCount;
  int get nodalAcceptedCount => _nodalAcceptedCount;
  int get nodalDeniedCount => _nodalDeniedCount;
  int get nodalTotalCount => _nodalTotalCount;
  bool get isLoadingNodalMetrics => _isLoadingNodalMetrics;

  List<InspectionRecord> get citizenVerifiedReports => _citizenVerifiedReports;
  bool get isLoadingCitizenReports => _isLoadingCitizenReports;

  void _loadHistory() {
    _inspectionHistory = _storage.getInspections();
    notifyListeners();
  }

  /// Real-time Nodal Metrics directly from Backend Database
  Future<void> fetchNodalMetrics() async {
    _isLoadingNodalMetrics = true;
    notifyListeners();
    try {
      final response = await _apiClient.get('/inspections/metrics/nodal');
      if (response.success && response.data != null) {
        final data = response.data as Map<String, dynamic>;
        _nodalWaitingCount = data['waiting'] ?? 0;
        _nodalAcceptedCount = data['accepted'] ?? 0;
        _nodalDeniedCount = data['denied'] ?? 0;
        _nodalTotalCount = data['total'] ?? 0;
      }
    } catch (_) {}
    _isLoadingNodalMetrics = false;
    notifyListeners();
  }

  /// Fetch only statutory verified and accepted reports for citizens
  Future<List<InspectionRecord>> fetchCitizenVerifiedReports() async {
    _isLoadingCitizenReports = true;
    notifyListeners();
    try {
      final response = await _apiClient.get('/citizen/verified-reports');
      final listRaw = response.data?['items'] ?? response.data?['data'];
      if (response.success && listRaw is List) {
        _citizenVerifiedReports = listRaw
            .whereType<Map<String, dynamic>>()
            .map((item) => InspectionRecord.fromJson(item))
            .toList();
        _isLoadingCitizenReports = false;
        notifyListeners();
        return _citizenVerifiedReports;
      }
    } catch (_) {}
    _isLoadingCitizenReports = false;
    notifyListeners();
    return _citizenVerifiedReports;
  }


  /// Fetch all 12 statutory rules from backend legal_metrology_rules.json
  Future<List<Map<String, dynamic>>> fetchStatutoryRules() async {
    try {
      final response = await _apiClient.get('/compliance/rules');
      if (response.success && response.data != null && response.data!['rules'] != null) {
        _statutoryRules = List<Map<String, dynamic>>.from(response.data!['rules']);
        notifyListeners();
        return _statutoryRules;
      }
    } catch (_) {}
    return _statutoryRules;
  }

  /// Build authoritative InspectionRecord from backend compliance engine verdict.
  /// Never overrides backend rule_results, overall_status, or human-review flags locally.
  Future<InspectionRecord> evaluateCompliance({
    String? inspectionId,
    required OCRExtractedData extracted,
    required GS1Product gs1,
    required String storeName,
    String shopOwnerName = '',
    required String locationAddress,
    double latitude = 28.6139,
    double longitude = 77.2090,
    String imagePath = '',
    String unwarpedImagePath = '',
    bool isOffline = false,
  }) async {
    _isEvaluating = true;
    _statusMessage =
        'Recording Legal Metrology compliance verdict from backend engine...';
    notifyListeners();

    final bool hasBackendVerdict = !isOffline && extracted.overallStatus.isNotEmpty;
    final String resolvedOverallStatus = hasBackendVerdict
        ? extracted.overallStatus.toUpperCase()
        : 'REQUIRES_REVIEW';
    final bool isPassed = resolvedOverallStatus == 'COMPLIANT';
    final bool requiresReview = hasBackendVerdict
        ? (extracted.requiresHumanReview ||
            resolvedOverallStatus == 'REQUIRES_REVIEW' ||
            resolvedOverallStatus == 'INSUFFICIENT_DATA' ||
            resolvedOverallStatus == 'SERVICE_UNAVAILABLE')
        : true;
    final List<String> reviewReasons = hasBackendVerdict
        ? extracted.reviewReasons
        : const ['Offline or unanalyzed capture; queued for backend rule evaluation.'];
    final List<RuleViolation> ruleResults = extracted.ruleResults;

    final realId = (inspectionId != null && inspectionId.isNotEmpty)
        ? inspectionId
        : 'INSP-${DateTime.now().year}-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    final BlockchainReceipt? receipt =
        (extracted.evidenceHash != null && extracted.evidenceHash!.isNotEmpty)
            ? BlockchainReceipt(
                txHash: '',
                evidenceHash: extracted.evidenceHash!,
                blockNumber: '',
                timestamp: DateTime.now().toIso8601String(),
                channel: 'doca-evidentiary-channel',
                isAnchored: false,
              )
            : null;

    _currentInspection = InspectionRecord(
      id: realId,
      barcode: extracted.barcode.isNotEmpty ? extracted.barcode : gs1.gtin,
      productName: gs1.productName,
      storeName: storeName,
      shopOwnerName: shopOwnerName,
      locationAddress: locationAddress,
      latitude: latitude,
      longitude: longitude,
      timestamp: DateTime.now(),
      isCompliant: isPassed,
      overallStatus: resolvedOverallStatus,
      requiresHumanReview: requiresReview,
      reviewReasons: reviewReasons,
      imagePath: imagePath,
      unwarpedImagePath: unwarpedImagePath,
      extractedData: extracted,
      violations: ruleResults,
      blockchainReceipt: receipt,
      isSynced: !isOffline,
      status: resolvedOverallStatus,
    );

    await _storage.saveInspection(_currentInspection!);
    _inspectionHistory.removeWhere((e) => e.id == realId);
    _inspectionHistory.insert(0, _currentInspection!);

    _isEvaluating = false;
    _statusMessage = null;
    notifyListeners();
    return _currentInspection!;
  }

  /// Submit Finalized Dossier directly to Nodal Verifier
  Future<bool> submitToNodalVerifier({
    required String inspectionId,
    required String shopName,
    required String shopOwnerName,
    required String shopAddress,
    required String inspectorNotes,
    required List<Map<String, dynamic>> violationRules,
    List<String>? evidenceImages,
  }) async {
    _isCommittingBlockchain = true;
    _statusMessage =
        'Transmitting inspection dossier to Nodal Verification Authority (S. K. Sharma)...';
    notifyListeners();

    try {
      final response = await _apiClient.post(
        '/inspections/$inspectionId/submit-nodal',
        body: {
          'shop_name': shopName,
          'shop_owner_name': shopOwnerName,
          'shop_address': shopAddress,
          'notes': inspectorNotes,
          'violation_rules': violationRules,
          if (evidenceImages != null && evidenceImages.isNotEmpty)
            'evidence_images': evidenceImages,
        },
      );

      if (response.success) {
        if (_currentInspection != null && _currentInspection!.id == inspectionId) {
          _currentInspection = InspectionRecord(
            id: _currentInspection!.id,
            barcode: _currentInspection!.barcode,
            productName: _currentInspection!.productName,
            storeName: shopName.isNotEmpty ? shopName : _currentInspection!.storeName,
            shopOwnerName: shopOwnerName.isNotEmpty ? shopOwnerName : _currentInspection!.shopOwnerName,
            locationAddress: shopAddress.isNotEmpty ? shopAddress : _currentInspection!.locationAddress,
            latitude: _currentInspection!.latitude,
            longitude: _currentInspection!.longitude,
            timestamp: _currentInspection!.timestamp,
            isCompliant: _currentInspection!.isCompliant,
            imagePath: _currentInspection!.imagePath,
            unwarpedImagePath: _currentInspection!.unwarpedImagePath,
            extractedData: _currentInspection!.extractedData,
            violations: _currentInspection!.violations,
            blockchainReceipt: _currentInspection!.blockchainReceipt,
            legalNoticePdfUrl: _currentInspection!.legalNoticePdfUrl,
            isSynced: true,
            inspectorRemarks: inspectorNotes,
            status: 'unverified',
          );
          await _storage.saveInspection(_currentInspection!);
          final idx = _inspectionHistory.indexWhere((e) => e.id == inspectionId);
          if (idx >= 0) _inspectionHistory[idx] = _currentInspection!;
        }

        _isCommittingBlockchain = false;
        _statusMessage = null;
        notifyListeners();
        return true;
      } else {
        _isCommittingBlockchain = false;
        _statusMessage = response.message ?? 'Failed to submit to Nodal Verifier';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _isCommittingBlockchain = false;
      _statusMessage = 'Nodal Submission Error: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  void setInspectionSynced(String id, {required bool isSynced}) {
    final index = _inspectionHistory.indexWhere((e) => e.id == id);
    if (index >= 0) {
      final old = _inspectionHistory[index];
      _inspectionHistory[index] = InspectionRecord(
        id: old.id,
        barcode: old.barcode,
        productName: old.productName,
        storeName: old.storeName,
        shopOwnerName: old.shopOwnerName,
        locationAddress: old.locationAddress,
        latitude: old.latitude,
        longitude: old.longitude,
        timestamp: old.timestamp,
        isCompliant: old.isCompliant,
        imagePath: old.imagePath,
        unwarpedImagePath: old.unwarpedImagePath,
        extractedData: old.extractedData,
        violations: old.violations,
        blockchainReceipt: old.blockchainReceipt,
        legalNoticePdfUrl: old.legalNoticePdfUrl,
        isSynced: isSynced,
        inspectorRemarks: old.inspectorRemarks,
        status: old.status,
      );
      _storage.saveInspection(_inspectionHistory[index]);
      notifyListeners();
    }
  }

  /// Commit SHA-256 Tamper-Proof Evidence to Ledger
  Future<BlockchainReceipt> commitEvidenceToBlockchain(
      InspectionRecord record) async {
    _isCommittingBlockchain = true;
    _statusMessage =
        'Anchoring cryptographic SHA-256 hash to Hyperledger Fabric...';
    notifyListeners();

    final payload =
        '${record.id}|${record.timestamp.toIso8601String()}|${record.barcode}|${record.violations.length}';
    final bytes = utf8.encode(payload);
    final sha256Hash = sha256.convert(bytes).toString();

    try {
      final response = await _apiClient.post(
        AppConstants.evidenceCommit,
        body: {
          'inspection_id': record.id,
          'sha256_hash': sha256Hash,
          'timestamp': record.timestamp.toIso8601String(),
          'violations': record.violations.map((e) => e.toJson()).toList(),
        },
      );

      if (response.success && response.data != null) {
        final receipt = BlockchainReceipt.fromJson(response.data!);
        _updateRecordWithReceipt(record.id, receipt);
        _isCommittingBlockchain = false;
        _statusMessage = null;
        notifyListeners();
        return receipt;
      } else {
        final errorMsg = response.message ?? 'Failed to anchor evidence to blockchain';
        _isCommittingBlockchain = false;
        _statusMessage = errorMsg;
        notifyListeners();
        throw Exception(errorMsg);
      }
    } catch (e) {
      _isCommittingBlockchain = false;
      _statusMessage = 'Blockchain Anchor Error: ${e.toString()}';
      notifyListeners();
      rethrow;
    }
  }

  void _updateRecordWithReceipt(String id, BlockchainReceipt receipt) {
    if (_currentInspection?.id == id) {
      _currentInspection = InspectionRecord(
        id: _currentInspection!.id,
        barcode: _currentInspection!.barcode,
        productName: _currentInspection!.productName,
        storeName: _currentInspection!.storeName,
        shopOwnerName: _currentInspection!.shopOwnerName,
        locationAddress: _currentInspection!.locationAddress,
        latitude: _currentInspection!.latitude,
        longitude: _currentInspection!.longitude,
        timestamp: _currentInspection!.timestamp,
        isCompliant: _currentInspection!.isCompliant,
        imagePath: _currentInspection!.imagePath,
        unwarpedImagePath: _currentInspection!.unwarpedImagePath,
        extractedData: _currentInspection!.extractedData,
        violations: _currentInspection!.violations,
        blockchainReceipt: receipt,
        legalNoticePdfUrl: '${_apiClient.baseUrl}/inspections/$id/export/pdf',
        isSynced: true,
        inspectorRemarks: _currentInspection!.inspectorRemarks,
        status: _currentInspection!.status,
      );
      _storage.saveInspection(_currentInspection!);
    }

    final index = _inspectionHistory.indexWhere((e) => e.id == id);
    if (index >= 0) {
      _inspectionHistory[index] = _currentInspection!;
    }
  }

  /// Update inspector comments/notes on an inspection record
  Future<bool> updateInspectionNotes(String id, String notes) async {
    if (_currentInspection != null && _currentInspection!.id == id) {
      _currentInspection = InspectionRecord(
        id: _currentInspection!.id,
        barcode: _currentInspection!.barcode,
        productName: _currentInspection!.productName,
        storeName: _currentInspection!.storeName,
        shopOwnerName: _currentInspection!.shopOwnerName,
        locationAddress: _currentInspection!.locationAddress,
        latitude: _currentInspection!.latitude,
        longitude: _currentInspection!.longitude,
        timestamp: _currentInspection!.timestamp,
        isCompliant: _currentInspection!.isCompliant,
        imagePath: _currentInspection!.imagePath,
        unwarpedImagePath: _currentInspection!.unwarpedImagePath,
        extractedData: _currentInspection!.extractedData,
        violations: _currentInspection!.violations,
        blockchainReceipt: _currentInspection!.blockchainReceipt,
        legalNoticePdfUrl: _currentInspection!.legalNoticePdfUrl,
        isSynced: _currentInspection!.isSynced,
        inspectorRemarks: notes,
        status: _currentInspection!.status,
      );
      _storage.saveInspection(_currentInspection!);
    }

    final index = _inspectionHistory.indexWhere((e) => e.id == id);
    if (index >= 0 && _currentInspection != null) {
      _inspectionHistory[index] = _currentInspection!;
    }
    notifyListeners();

    try {
      final response = await _apiClient.patch(
        '/inspections/$id/comment',
        body: {'notes': notes},
      );
      return response.success;
    } catch (_) {
      return false;
    }
  }

  /// Fetch live inspection status from backend
  Future<InspectionRecord?> fetchInspectionStatus(String id) async {
    try {
      final response = await _apiClient.get('/inspections/$id');
      if (response.success && response.data != null) {
        final updatedRecord = InspectionRecord.fromJson(response.data!);
        if (_currentInspection?.id == id) {
          _currentInspection = updatedRecord;
        }
        final index = _inspectionHistory.indexWhere((e) => e.id == id);
        if (index >= 0) {
          _inspectionHistory[index] = updatedRecord;
        } else {
          _inspectionHistory.insert(0, updatedRecord);
        }
        _storage.saveInspection(updatedRecord);
        notifyListeners();
        return updatedRecord;
      }
    } catch (_) {}
    return _currentInspection;
  }

  /// Nodal Verifier: Fetch all pending dossiers awaiting scrutiny
  Future<List<InspectionRecord>> fetchPendingNodalInspections() async {
    try {
      final response = await _apiClient.get('/inspections/pending-nodal');
      final listRaw = response.data?['items'] ?? response.data?['data'];
      if (response.success && listRaw is List) {
        return listRaw
            .whereType<Map<String, dynamic>>()
            .map((item) => InspectionRecord.fromJson(item))
            .toList();
      }
    } catch (_) {}

    // Fallback to local storage records with unverified / pending status
    return _inspectionHistory
        .where((e) => e.status.toLowerCase() == 'unverified' || e.status.toLowerCase().contains('pending'))
        .toList();
  }

  /// Nodal Verifier: Record scrutiny decision (Accept & Send to Commissioner OR Deny & Reject)
  Future<bool> submitNodalDecision({
    required String inspectionId,
    required String decision,
    required String comment,
    String verifierName = 'Nodal Officer S. K. Sharma',
  }) async {
    _isCommittingBlockchain = true;
    _statusMessage = 'Recording Nodal Verifier decision ($decision)...';
    notifyListeners();

    try {
      final response = await _apiClient.post(
        '/inspections/$inspectionId/nodal-decision',
        body: {
          'decision': decision,
          'verifier_comment': comment,
          'verifier_name': verifierName,
        },
      );

      final isAccept = decision.toUpperCase() == 'ACCEPT';
      final newStatus = isAccept ? 'verified_accepted' : 'verified_rejected';

      if (response.success) {
        if (_currentInspection != null && _currentInspection!.id == inspectionId) {
          _currentInspection = InspectionRecord(
            id: _currentInspection!.id,
            barcode: _currentInspection!.barcode,
            productName: _currentInspection!.productName,
            storeName: _currentInspection!.storeName,
            shopOwnerName: _currentInspection!.shopOwnerName,
            locationAddress: _currentInspection!.locationAddress,
            latitude: _currentInspection!.latitude,
            longitude: _currentInspection!.longitude,
            timestamp: _currentInspection!.timestamp,
            isCompliant: _currentInspection!.isCompliant,
            imagePath: _currentInspection!.imagePath,
            unwarpedImagePath: _currentInspection!.unwarpedImagePath,
            extractedData: _currentInspection!.extractedData,
            violations: _currentInspection!.violations,
            blockchainReceipt: _currentInspection!.blockchainReceipt,
            legalNoticePdfUrl: _currentInspection!.legalNoticePdfUrl,
            isSynced: true,
            inspectorRemarks: _currentInspection!.inspectorRemarks,
            status: newStatus,
            verifierComment: comment,
            verifierDecision: isAccept ? 'ACCEPTED' : 'REJECTED',
            commissionerStatus: isAccept ? 'FORWARDED_FOR_DIGITAL_SIGNATURE' : 'NOT_FORWARDED',
            verifiedAt: DateTime.now().toIso8601String(),
          );
          await _storage.saveInspection(_currentInspection!);
        }

        final idx = _inspectionHistory.indexWhere((e) => e.id == inspectionId);
        if (idx >= 0 && _currentInspection != null) {
          _inspectionHistory[idx] = _currentInspection!;
          await _storage.saveInspection(_currentInspection!);
        }

        await fetchNodalMetrics();
        await fetchCitizenVerifiedReports();

        _isCommittingBlockchain = false;
        _statusMessage = null;
        notifyListeners();
        return true;
      } else {
        _isCommittingBlockchain = false;
        _statusMessage = response.message ?? 'Failed to record Nodal decision';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _isCommittingBlockchain = false;
      _statusMessage = 'Nodal Decision Error: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }

  /// Fetch all dossiers forwarded to Commissioner for digital signature
  Future<List<InspectionRecord>> fetchPendingCommissionerInspections() async {
    try {
      final response = await _apiClient.get('/inspections/pending-commissioner');
      final listRaw = response.data?['items'] ?? response.data?['data'];
      if (response.success && listRaw is List) {
        return listRaw
            .whereType<Map<String, dynamic>>()
            .map((item) => InspectionRecord.fromJson(item))
            .toList();
      }
    } catch (_) {}
    return _inspectionHistory
        .where((e) =>
            e.status == 'verified_accepted' ||
            e.commissionerStatus == 'FORWARDED_FOR_DIGITAL_SIGNATURE')
        .toList();
  }

  /// Commissioner applies digital signature to the forwarded dossier
  Future<bool> submitCommissionerSignature({
    required String inspectionId,
    required String commissionerName,
    required String remarks,
  }) async {
    _isCommittingBlockchain = true;
    _statusMessage = 'Applying Commissioner Digital Signature & issuing Notice...';
    notifyListeners();

    try {
      final token = _storage.getToken();
      if (token == null || token.isEmpty) {
        _isCommittingBlockchain = false;
        _statusMessage = 'Authentication required. Please log in as Commissioner.';
        notifyListeners();
        return false;
      }

      final response = await _apiClient.post(
        '/inspections/$inspectionId/commissioner-sign',
        body: {
          'commissioner_name': commissionerName,
          'remarks': remarks,
        },
      );

      if (response.success) {
        if (_currentInspection != null && _currentInspection!.id == inspectionId) {
          _currentInspection = InspectionRecord(
            id: _currentInspection!.id,
            barcode: _currentInspection!.barcode,
            productName: _currentInspection!.productName,
            storeName: _currentInspection!.storeName,
            shopOwnerName: _currentInspection!.shopOwnerName,
            locationAddress: _currentInspection!.locationAddress,
            latitude: _currentInspection!.latitude,
            longitude: _currentInspection!.longitude,
            timestamp: _currentInspection!.timestamp,
            isCompliant: _currentInspection!.isCompliant,
            imagePath: _currentInspection!.imagePath,
            unwarpedImagePath: _currentInspection!.unwarpedImagePath,
            extractedData: _currentInspection!.extractedData,
            violations: _currentInspection!.violations,
            blockchainReceipt: _currentInspection!.blockchainReceipt,
            legalNoticePdfUrl: _currentInspection!.legalNoticePdfUrl,
            isSynced: true,
            inspectorRemarks: _currentInspection!.inspectorRemarks,
            status: 'signed_notice_issued',
            verifierComment: _currentInspection!.verifierComment,
            verifierDecision: _currentInspection!.verifierDecision,
            commissionerStatus: 'DIGITALLY_SIGNED_AND_ISSUED',
            verifiedAt: _currentInspection!.verifiedAt,
          );
          await _storage.saveInspection(_currentInspection!);
        }

        final idx = _inspectionHistory.indexWhere((e) => e.id == inspectionId);
        if (idx >= 0 && _currentInspection != null) {
          _inspectionHistory[idx] = _currentInspection!;
          await _storage.saveInspection(_currentInspection!);
        }

        await fetchNodalMetrics();
        await fetchCitizenVerifiedReports();

        _isCommittingBlockchain = false;
        _statusMessage = null;
        notifyListeners();
        return true;
      } else {
        _isCommittingBlockchain = false;
        _statusMessage = response.message ?? 'Failed to apply Digital Signature';
        notifyListeners();
        return false;
      }
    } catch (e) {
      _isCommittingBlockchain = false;
      _statusMessage = 'Commissioner Sign Error: ${e.toString()}';
      notifyListeners();
      return false;
    }
  }
}

