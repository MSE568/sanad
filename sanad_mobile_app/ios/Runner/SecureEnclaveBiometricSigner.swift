import CryptoKit
import Foundation
import LocalAuthentication
import Security

/// Hardware-backed Apple Secure Enclave `ECDSA P-256` Biometric Signer (`SANAD_04 & SANAD_13`).
/// Uses iOS Keychain (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) + `.biometryCurrentSet`
/// access control and `LAContext` Arabic biometric prompt (never plaintext `UserDefaults`).
final class SecureEnclaveBiometricSigner {
  static let shared = SecureEnclaveBiometricSigner()
  private let keyAlias = "eg.gov.sanad.healthcare.se.ecdsa.p256.v2"

  private init() {}

  func isHardwareBiometricSupported() -> Bool {
    guard SecureEnclave.isAvailable else { return false }
    let ctx = LAContext()
    var err: NSError?
    return ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
  }

  private func saveKeyDataToKeychain(_ data: Data) throws {
    let deleteQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: keyAlias,
    ]
    SecItemDelete(deleteQuery as CFDictionary)

    let addQuery: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: keyAlias,
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    let status = SecItemAdd(addQuery as CFDictionary, nil)
    guard status == errSecSuccess else {
      throw NSError(
        domain: "eg.gov.sanad.healthcare",
        code: Int(status),
        userInfo: [NSLocalizedDescriptionKey: "KEYCHAIN_SAVE_FAILED_\(status)"]
      )
    }
  }

  private func loadKeyDataFromKeychain() -> Data? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrAccount as String: keyAlias,
      kSecReturnData as String: true,
      kSecMatchLimit as String: kSecMatchLimitOne,
    ]
    var item: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &item)
    guard status == errSecSuccess else { return nil }
    return item as? Data
  }

  func enrollAndExportPublicKey() throws -> [String: String] {
    guard SecureEnclave.isAvailable else {
      throw NSError(
        domain: "eg.gov.sanad.healthcare",
        code: -1,
        userInfo: [NSLocalizedDescriptionKey: "SECURE_ENCLAVE_UNAVAILABLE"]
      )
    }
    var accessErr: Unmanaged<CFError>?
    guard let accessControl = SecAccessControlCreateWithFlags(
      kCFAllocatorDefault,
      kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
      [.privateKeyUsage, .biometryCurrentSet],
      &accessErr
    ) else {
      throw (accessErr?.takeRetainedValue() as Error?) ?? NSError(
        domain: "eg.gov.sanad.healthcare",
        code: -10,
        userInfo: [NSLocalizedDescriptionKey: "SEC_ACCESS_CONTROL_CREATE_FAILED"]
      )
    }
    let privKey = try SecureEnclave.P256.Signing.PrivateKey(accessControl: accessControl)
    try saveKeyDataToKeychain(privKey.dataRepresentation)
    let spkiB64 = privKey.publicKey.derRepresentation.base64EncodedString()
    return [
      "biometric_key_id": keyAlias,
      "public_key_spki_base64": spkiB64,
    ]
  }

  func signChallengeNonce(
    _ nonce: String,
    completion: @escaping (Result<[String: String], Error>) -> Void
  ) {
    let trimmed = nonce.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      completion(.failure(NSError(
        domain: "eg.gov.sanad.healthcare",
        code: -2,
        userInfo: [NSLocalizedDescriptionKey: "EMPTY_CHALLENGE_NONCE"]
      )))
      return
    }
    guard SecureEnclave.isAvailable, let savedRep = loadKeyDataFromKeychain() else {
      completion(.failure(NSError(
        domain: "eg.gov.sanad.healthcare",
        code: -3,
        userInfo: [NSLocalizedDescriptionKey: "BIOMETRIC_KEY_NOT_ENROLLED"]
      )))
      return
    }

    let laContext = LAContext()
    laContext.localizedFallbackTitle = ""
    laContext.evaluatePolicy(
      .deviceOwnerAuthenticationWithBiometrics,
      localizedReason: "تأكيد الهوية البيومترية للتطبيق الطبي سَنَد"
    ) { [weak self] granted, authError in
      guard let self = self else { return }
      guard granted else {
        DispatchQueue.main.async {
          completion(.failure(authError ?? NSError(
            domain: "eg.gov.sanad.healthcare",
            code: -4,
            userInfo: [NSLocalizedDescriptionKey: "BIOMETRIC_AUTH_CANCELED"]
          )))
        }
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let privKey = try SecureEnclave.P256.Signing.PrivateKey(
            dataRepresentation: savedRep,
            authenticationContext: laContext
          )
          let sig = try privKey.signature(for: Data(trimmed.utf8))
          let payload: [String: String] = [
            "biometric_key_id": self.keyAlias,
            "public_key_spki_base64": privKey.publicKey.derRepresentation.base64EncodedString(),
            "signature_base64": sig.derRepresentation.base64EncodedString(),
          ]
          DispatchQueue.main.async {
            completion(.success(payload))
          }
        } catch {
          // If biometry changed (.biometryCurrentSet invalidated key), clear corrupted key alias so re-enroll works
          let nsErr = error as NSError
          if nsErr.code == Int(errSecItemNotFound) || nsErr.domain == NSOSStatusErrorDomain {
            let deleteQuery: [String: Any] = [
              kSecClass as String: kSecClassGenericPassword,
              kSecAttrAccount as String: self.keyAlias,
            ]
            SecItemDelete(deleteQuery as CFDictionary)
          }
          DispatchQueue.main.async {
            completion(.failure(NSError(
              domain: "eg.gov.sanad.healthcare",
              code: -5,
              userInfo: [NSLocalizedDescriptionKey: "BIOMETRIC_KEY_INVALIDATED_REENROLL_REQUIRED"]
            )))
          }
        }
      }
    }
  }
}
