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

    func testLayoutInTheMiddleOfASwipeLeavesTheOffsetAlone() {
        let browser = MediaBrowser(media: [Media(image: UIImage()), Media(image: UIImage())])
        browser.loadViewIfNeeded()
        browser.view.frame = CGRect(x: 0, y: 0, width: 320, height: 480)
        browser.layoutVisiblePages()
        let pageWidth = browser.pagingScrollView.bounds.width

        browser.pagingScrollView.contentOffset.x = pageWidth * 0.4
        browser.layoutVisiblePages()
        XCTAssertEqual(browser.pagingScrollView.contentOffset.x, pageWidth * 0.4)

        browser.currentPageIndex = 1
        browser.view.frame = CGRect(x: 0, y: 0, width: 480, height: 320)
        browser.layoutVisiblePages()
        XCTAssertEqual(browser.pagingScrollView.contentOffset.x, browser.pagingScrollView.bounds.width)
    }

    func testVideoIsSharedAsItsFileAndPhotoAsItsImage() {
        let file = URL(fileURLWithPath: "/tmp/clip.mp4")
        let video = Media(videoURL: file)
        video.caption = "Clip"
        XCTAssertTrue(video.canBeShared)
        let shared = expectation(description: "video")
        video.shareItems { items in
            XCTAssertEqual(items.first as? URL, file)
            XCTAssertEqual(items.last as? String, "Clip")
            shared.fulfill()
        }

        let unloaded = Media(url: URL(string: "https://example.com/a.jpg")!)
        XCTAssertFalse(unloaded.canBeShared)
        let nothing = expectation(description: "unloaded photo")
        unloaded.shareItems { items in
            XCTAssertTrue(items.isEmpty)
            nothing.fulfill()
        }

        let missing = expectation(description: "video without a file")
        missing.assertForOverFulfill = true
        let empty = Media(image: UIImage())
        empty.isVideo = true
        empty.getVideoURL { url in
            XCTAssertNil(url)
            missing.fulfill()
        }
        wait(for: [shared, nothing, missing], timeout: 1)
    }

    func testThumbnailThatLeftTheGridGivesUpItsImage() {
        let full = Media(image: UIImage())
        let thumbnail = Media(image: UIImage())
        let browser = MediaBrowser(media: [full])
        browser.loadViewIfNeeded()
        full.loadUnderlyingImageAndNotify()
        thumbnail.loadUnderlyingImageAndNotify()
        XCTAssertTrue(browser.mediaAtIndex(index: 0) === full)

        browser.releaseThumbnail(thumbnail)
        browser.releaseThumbnail(full)

        XCTAssertNil(thumbnail.underlyingImage)
        XCTAssertNotNil(full.underlyingImage)
    }

    func testPhotoAndGridCellAreNamedForVoiceOver() {
        let captioned = Media(image: UIImage(), caption: "Sunset")
        let browser = MediaBrowser(media: [captioned, Media(videoURL: URL(fileURLWithPath: "/tmp/clip.mp4"))])
        browser.displayMediaNavigationArrows = true
        browser.loadViewIfNeeded()

        XCTAssertEqual(captioned.accessibilityName(at: 0), "Sunset")
        XCTAssertEqual(browser.mediaAtIndex(index: 1)?.accessibilityName(at: 1), "Video 2")
        XCTAssertEqual(browser.previousButton?.accessibilityLabel, "Previous")
        XCTAssertEqual(browser.nextButton?.accessibilityLabel, "Next")
    }
}
