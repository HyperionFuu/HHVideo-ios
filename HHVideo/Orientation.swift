import SwiftUI
import UIKit

/// 全局方向开关：播放页允许全方向，其它页面锁定竖屏。
final class OrientationManager {
    static let shared = OrientationManager()
    var mask: UIInterfaceOrientationMask = .portrait
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationManager.shared.mask
    }
}

enum OrientationHelper {

    static func lockPortrait() {
        set(.portrait)
    }

    static func allowAll() {
        set(.allButUpsideDown)
    }

    static func forceLandscape() {
        set(.landscape)
    }

    static func set(_ mask: UIInterfaceOrientationMask) {
        OrientationManager.shared.mask = mask
        if #available(iOS 16.0, *) {
            guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first else { return }
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask))
            for window in scene.windows {
                window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            }
        } else {
            let value: Int
            switch mask {
            case .portrait:
                value = UIInterfaceOrientation.portrait.rawValue
            case .landscape:
                value = UIInterfaceOrientation.landscapeRight.rawValue
            default:
                value = UIInterfaceOrientation.portrait.rawValue
            }
            UIDevice.current.setValue(value, forKey: "orientation")
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }
}