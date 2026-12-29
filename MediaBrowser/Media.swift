//
//  Media.swift
//  MediaBrowser
//
//  Created by Seungyoun Yi on 2017. 9. 6..
//  Copyright © 2017년 Seungyoun Yi. All rights reserved.
//
//

import UIKit
import Photos
import SDWebImage

let MEDIA_LOADING_DID_END_NOTIFICATION  = "MEDIA_LOADING_DID_END_NOTIFICATION"
let MEDIA_PROGRESS_NOTIFICATION  = "MEDIA_PROGRESS_NOTIFICATION"

let PHInvalidImageRequestID = PHImageRequestID(0)

/// Media is object for photo and video
///
/// `@unchecked Sendable`: image/asset loading runs on background queues, but
/// every mutation of this object's state is dispatched to the main queue (see
/// `imageLoadingComplete()` / the `DispatchQueue.main.async` hops in the load
/// methods), so instances are effectively main-thread confined at runtime.
@objcMembers
open class Media: NSObject, @unchecked Sendable {
    
    /// caption
    public var caption = ""
    
    /// emptyImage
    public var emptyImage = true
    
    /// isVideo
    public var isVideo = false
    
    /// underlyingImage
    public var underlyingImage: UIImage?
    public var placeholderImage: UIImage?

    private let uuid = NSUUID().uuidString
    private var image: UIImage?
    private var photoURL: URL?
    private var asset: PHAsset?
    private var assetTargetSize = CGSize.zero
    
    private var loadingInProgress = false
    private var operation: SDWebImageOperation?
    private var assetRequestID = PHInvalidImageRequestID
    
    //MARK: - Init
    /// init
    public override init() {}

    
    /// init with image
    public convenience init(image: UIImage) {
        self.init()
        self.image = image
    }
    
    /// init with image and caption
    public convenience init(image: UIImage, caption: String) {
        self.init()
        self.image = image
        self.caption = caption
    }

    /// init with image url and caption
    public convenience init(url: URL, caption: String) {
        self.init()
        self.photoURL = url
        self.caption = caption
    }

    /// init with image url
    public convenience init(url: URL) {
        self.init()
        self.photoURL = url
    }

    /// init with PHAsset and targetSize
    public convenience init(asset: PHAsset, targetSize: CGSize) {
        self.init()
        
        self.asset = asset
        assetTargetSize = targetSize
        isVideo = asset.mediaType == PHAssetMediaType.video
    }
    
    /// init with video URL
    public convenience init(videoURL: URL, previewImageURL: URL? = nil) {
        self.init()
    
        self.videoURL = videoURL
        isVideo = true
        emptyImage = (previewImageURL == nil) ? true : false
        self.photoURL = previewImageURL
    }

    //MARK: - Video

    private var _videoURL: URL?
    
    /// Set video URL
    public var videoURL: URL? {
        set {
            setVideoURL(url: newValue)
        }
        get {
            return self._videoURL
        }
    }

    func setVideoURL(url: URL?) {
        self._videoURL = url
        isVideo = true
    }

    func getVideoURL(completion: @escaping (URL?) -> ()) {
        if let vurl = videoURL {
            completion(vurl)
        } else if let a = asset {
            if a.mediaType == PHAssetMediaType.video {
                let options = PHVideoRequestOptions()
                options.isNetworkAccessAllowed = true
                
                PHImageManager.default().requestAVAsset(
                    forVideo: a,
                    options: options,
                    resultHandler: { asset, audioMix, info in
                        if let urlAsset = asset as? AVURLAsset {
                            completion(urlAsset.url)
                        } else {
                            completion(nil)
                        }
                })
            } else {
                completion(nil)
            }
        } else {
            completion(nil)
        }
    }

    /// The caption, or the position when there is no caption.
    func accessibilityName(at index: Int) -> String {
        caption.isEmpty ? "\(isVideo ? "Video" : "Photo") \(index + 1)" : caption
    }

    /// A photo can be shared once its image has loaded, a video once it has a file to hand over.
    var canBeShared: Bool {
        isVideo ? (videoURL != nil || asset?.mediaType == .video) : underlyingImage != nil
    }

    /// What the share sheet receives: the video file or the loaded image, then the caption.
    /// Empty when there is nothing to share.
    func shareItems(completion: @escaping @Sendable ([any Sendable]) -> ()) {
        let caption: [any Sendable] = caption.isEmpty ? [] : [caption]

        if isVideo {
            getVideoURL { url in
                completion(url.map { [$0] + caption } ?? [])
            }
        } else if let image = underlyingImage {
            completion([image] + caption)
        } else {
            completion([])
        }
    }

    //MARK: - Photo Protocol Methods
    func loadUnderlyingImageAndNotify() {
        assert(Thread.current.isMainThread, "This method must be called on the main thread.")
        
        if loadingInProgress {
            return
        }
        
        loadingInProgress = true
        
        //try {
            if underlyingImage != nil {
                imageLoadingComplete()
            } else {
                performLoadUnderlyingImageAndNotify()
            }
        //}
        //catch (NSException exception) {
        //    underlyingImage = nil
        //    loadingInProgress = false
        //    imageLoadingComplete()
        //}
    }

    // Set the underlyingImage
    func performLoadUnderlyingImageAndNotify() {
        // Get underlying image
        if let img = image {
            // We have UIImage!
            underlyingImage = img
            imageLoadingComplete()
        } else if let purl = photoURL {
            // Check what type of url it is
            if purl.scheme?.lowercased() == "assets-library" {
                // Load from assets library
//                performLoadUnderlyingImageAndNotifyWithAssetsLibraryURL(url: purl)
            } else if purl.isFileURL {
                // Load from local file async
                performLoadUnderlyingImageAndNotifyWithLocalFileURL(url: purl)
            } else {
                // Load async from web (using SDWebImage)
                performLoadUnderlyingImageAndNotifyWithWebURL(url: purl)
            }
        } else if let a = asset {
            // Load from photos asset
            performLoadUnderlyingImageAndNotifyWithAsset(asset: a, targetSize: assetTargetSize)
        } else {
            // Image is empty
            imageLoadingComplete()
        }
    }

    // Load from local file
    private func performLoadUnderlyingImageAndNotifyWithWebURL(url: URL) {
        operation = SDWebImageManager.shared.loadImage(with: url, options: [], progress: { (receivedSize, expectedSize, targetURL) in
            let dict = [
            "progress" : min(1.0, CGFloat(receivedSize)/CGFloat(expectedSize)),
            "photo" : self
            ] as [String : Any]
            
            NotificationCenter.default.post(name: NSNotification.Name(rawValue: MEDIA_PROGRESS_NOTIFICATION), object: dict)
            
        }) { [weak self] (image, _, error, cacheType, finish, imageUrl) in
            guard let wself = self else { return }
            
            DispatchQueue.main.async {
                if let _image = image {
                    wself.underlyingImage = _image
                }
                
                DispatchQueue.main.async() {
                    wself.imageLoadingComplete()
                }
            }
        }
    }
    
    // Load from local file
    private func performLoadUnderlyingImageAndNotifyWithLocalFileURL(url: URL) {
        DispatchQueue.global(qos: .default).async {
            let path = url.path
            self.underlyingImage = UIImage(contentsOfFile: path)
            DispatchQueue.main.async() {
                self.imageLoadingComplete()
            }
            //}
            
            
        }
    }
    
    // Load from asset library async
    /* Ramesh: My case no need to assess from Library
    private func performLoadUnderlyingImageAndNotifyWithAssetsLibraryURL(url: URL) {
        DispatchQueue.global(qos: .default).async {
            let assetslibrary = ALAssetsLibrary()
            assetslibrary.asset(
                for: url,
                resultBlock: { asset in
                    let rep = asset?.defaultRepresentation()
                    guard let cgImage = rep?.fullScreenImage().takeUnretainedValue() else { return }
                    self.underlyingImage = UIImage(cgImage: cgImage)
                    
                    DispatchQueue.main.async() {
                        self.imageLoadingComplete()
                    }
            },
                    failureBlock: { error in
                        self.underlyingImage = nil
                        
                        DispatchQueue.main.async() {
                            self.imageLoadingComplete()
                        }
                    })
        }
    }
     */

    // Load from photos library
    private func performLoadUnderlyingImageAndNotifyWithAsset(asset: PHAsset, targetSize: CGSize) {
        let imageManager = PHImageManager.default()
        
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.resizeMode = .fast
        options.deliveryMode = .highQualityFormat
        options.isSynchronous = false
        options.progressHandler = { progress, error, stop, info in
            let dict = [
                "progress" : progress,
                "photo" : self
            ] as [String : Any]
            
            NotificationCenter.default.post(name: NSNotification.Name(rawValue: MEDIA_PROGRESS_NOTIFICATION), object: dict)
        }
        
        assetRequestID = imageManager.requestImage(
            for: asset,
            targetSize: targetSize,
            contentMode: PHImageContentMode.aspectFit,
            options: options,
                resultHandler: { result, info in
                DispatchQueue.main.async() {
                    self.underlyingImage = result
                    self.imageLoadingComplete()
                }
            })
    }

    /// Release if we can get it again from path or url
    public func unloadUnderlyingImage() {
        loadingInProgress = false
        underlyingImage = nil
    }

    private func imageLoadingComplete() {
        assert(Thread.current.isMainThread, "This method must be called on the main thread.")
        
        // Complete so notify
        loadingInProgress = false
        
        // Notify on next run loop
        DispatchQueue.main.async() {
            self.postCompleteNotification()
        }
    }

    private func postCompleteNotification() {
        NotificationCenter.default.post(
            name: NSNotification.Name(rawValue: MEDIA_LOADING_DID_END_NOTIFICATION),
            object: self)
    }
    
    /// Cancel loading
    public func cancelAnyLoading() {
        if let op = self.operation {
            op.cancel()
            loadingInProgress = false
        } else if assetRequestID != PHInvalidImageRequestID {
            PHImageManager.default().cancelImageRequest(assetRequestID)
            assetRequestID = PHInvalidImageRequestID
        }
    }
    
    func equals(photo: Media) -> Bool {
        return uuid == photo.uuid
    }
}
