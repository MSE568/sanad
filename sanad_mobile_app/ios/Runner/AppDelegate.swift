import CallKit
import Flutter
import PushKit
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PKPushRegistryDelegate, CXProviderDelegate {
  private let biometricChannelName = "eg.gov.sanad/biometric_keystore"
  private let voipChannelName = "eg.gov.sanad/voip_pushkit"
  // Retained strongly on AppDelegate so PushKit VoIP registry is NEVER deallocated by ARC
  private var voipRegistry: PKPushRegistry?
  private var voipChannel: FlutterMethodChannel?
  private var cachedVoipTokenHex: String?
  private var callPayloadsByUuid: [UUID: [String: Any]] = [:]
  private var pendingVoipAction: [String: Any]?
  private lazy var callKitProvider: CXProvider = {
    let config = CXProviderConfiguration(localizedName: "سَنَد للطوارئ")
    config.supportsVideo = false
    config.maximumCallsPerCallGroup = 1
    config.supportedHandleTypes = [.generic, .phoneNumber]
    return CXProvider(configuration: config)
  }()

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    callKitProvider.setDelegate(self, queue: nil)
    let registry = PKPushRegistry(queue: .main)
    registry.delegate = self
    registry.desiredPushTypes = [.voIP]
    voipRegistry = registry
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let channel = FlutterMethodChannel(name: biometricChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      do {
        switch call.method {
        case "isHardwareBiometricAvailable":
          result(SecureEnclaveBiometricSigner.shared.isHardwareBiometricSupported())
        case "enrollBiometricPublicKey":
          result(try SecureEnclaveBiometricSigner.shared.enrollAndExportPublicKey())
        case "signChallengeNonce":
          let args = call.arguments as? [String: Any]
          let nonce = args?["nonce"] as? String ?? ""
          SecureEnclaveBiometricSigner.shared.signChallengeNonce(nonce) { outcome in
            switch outcome {
            case .success(let signed):
              result(signed["signature_base64"])
            case .failure(let error):
              result(FlutterError(code: "SECURE_ENCLAVE_ERROR", message: error.localizedDescription, details: nil))
            }
          }
        case "signChallengeNonceDetailed":
          let args = call.arguments as? [String: Any]
          let nonce = args?["nonce"] as? String ?? ""
          SecureEnclaveBiometricSigner.shared.signChallengeNonce(nonce) { outcome in
            switch outcome {
            case .success(let signed):
              result(signed)
            case .failure(let error):
              result(FlutterError(code: "SECURE_ENCLAVE_ERROR", message: error.localizedDescription, details: nil))
            }
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      } catch {
        result(FlutterError(code: "SECURE_ENCLAVE_ERROR", message: error.localizedDescription, details: nil))
      }
    }

    let channel = FlutterMethodChannel(name: voipChannelName, binaryMessenger: messenger)
    voipChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "getVoipPushToken":
        result(self?.cachedVoipTokenHex)
      case "getPendingVoipAction":
        result(self?.pendingVoipAction)
      case "clearPendingVoipAction":
        self?.pendingVoipAction = nil
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - PushKit VoIP Emergency Wakeup -> Synchronous CallKit Incoming Call (`SANAD_15`)
  func pushRegistry(
    _ registry: PKPushRegistry,
    didUpdate pushCredentials: PKPushCredentials,
    for type: PKPushType
  ) {
    guard type == .voIP else { return }
    let hexToken = pushCredentials.token.map { String(format: "%02x", $0) }.joined()
    cachedVoipTokenHex = hexToken
    voipChannel?.invokeMethod("onVoipTokenUpdated", arguments: hexToken)
  }

  func pushRegistry(
    _ registry: PKPushRegistry,
    didReceiveIncomingPushWith payload: PKPushPayload,
    for type: PKPushType,
    completion: @escaping () -> Void
  ) {
    guard type == .voIP else {
      completion()
      return
    }
    let dict = payload.dictionaryPayload
    let callerName = (dict["patient_name_ar"] as? String) ?? "استغاثة طوارئ سَنَد"
    let callUuid = UUID()
    callPayloadsByUuid[callUuid] = [
      "incident_id": (dict["incident_id"] as? String) ?? "",
      "patient_id": (dict["patient_id"] as? String) ?? "",
      "route": (dict["route"] as? String) ?? "",
      "patient_name_ar": callerName,
    ]
    let update = CXCallUpdate()
    update.localizedCallerName = callerName
    update.hasVideo = false
    callKitProvider.reportNewIncomingCall(with: callUuid, update: update) { _ in
      completion()
    }
  }

  // MARK: - CXProviderDelegate Call Lifecycle Handlers
  func providerDidReset(_ provider: CXProvider) {
    callPayloadsByUuid.removeAll()
  }

  func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
    let meta = callPayloadsByUuid[action.callUUID] ?? ["call_uuid": action.callUUID.uuidString]
    pendingVoipAction = ["event": "answered", "payload": meta]
    voipChannel?.invokeMethod("onCallKitAnswered", arguments: meta)
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
    let meta = callPayloadsByUuid.removeValue(forKey: action.callUUID) ?? ["call_uuid": action.callUUID.uuidString]
    voipChannel?.invokeMethod("onCallKitEnded", arguments: meta)
    action.fulfill()
  }
}
