import XCTest
import UIKit
@testable import MediaBrowser

@MainActor
final class BrowserTests: XCTestCase {

    func testBrowserThatWasNeverShownDeallocates() {
        // Deallocation used to build the video player and point its weak delegate at the dying browser.
        autoreleasepool { _ = MediaBrowser(media: []) }
    }

    func testMediaPassedToInitIsShownWithoutADelegate() {
        let media = Media(image: UIImage(), caption: "A photo")
        let browser = MediaBrowser(media: [media])
        browser.loadViewIfNeeded()

        XCTAssertTrue(browser.mediaAtIndex(index: 0) === media)
        XCTAssertTrue(browser.thumbPhotoAtIndex(index: 0) === media)
        XCTAssertNotNil(browser.captionViewForPhotoAtIndex(index: 0))
    }

    func testLeavingTheBrowserRestoresTheTitleAttributes() {
        let navigation = UINavigationController(rootViewController: UIViewController())
        navigation.navigationBar.tintColor = .blue
        navigation.navigationBar.titleTextAttributes = [.foregroundColor: UIColor.red]
        let browser = MediaBrowser(media: [Media(image: UIImage())])
        navigation.pushViewController(browser, animated: false)

        browser.storePreviousNavBarAppearance()
        browser.setNavBarAppearance(animated: false)
        browser.restorePreviousNavBarAppearance(animated: false)

        XCTAssertEqual(navigation.navigationBar.titleTextAttributes?[.foregroundColor] as? UIColor, .red)
    }
}
