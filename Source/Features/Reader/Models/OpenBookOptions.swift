//
//  OpenBookOptions.swift
//  Maktabah
//
//  Created by Ays on 10/10/26.
//

import Foundation

struct OpenBookOptions {
    var contentId: Int?
    var searchEvent: ReaderHighlightEvent?
    var annotationEvent: ReaderAnnotationEvent?
    var recordHistory: Bool = true
    var searchText: String?
    var searchMode: SearchMode?
    var nearDistance: Int = 10
    var targetAnnotation: Annotation?
    var highlightTerms: [String]?
    var textVersionIntent: LibraryTextVersionIntent
    /// The tab whose navigation stack shows the book. A book opened from a
    /// search result opens over the results and returns to them.
    var presentingMode: AppMode = .viewer

    init(
        contentId: Int? = nil,
        searchEvent: ReaderHighlightEvent? = nil,
        annotationEvent: ReaderAnnotationEvent? = nil,
        recordHistory: Bool = true,
        searchText: String? = nil,
        searchMode: SearchMode? = nil,
        nearDistance: Int = 10,
        targetAnnotation: Annotation? = nil,
        highlightTerms: [String]? = nil,
        textVersionIntent: LibraryTextVersionIntent = .preserve,
        presentingMode: AppMode = .viewer
    ) {
        self.contentId = contentId
        self.searchEvent = searchEvent
        self.annotationEvent = annotationEvent
        self.recordHistory = recordHistory
        self.searchText = searchText
        self.searchMode = searchMode
        self.nearDistance = nearDistance
        self.targetAnnotation = targetAnnotation
        self.highlightTerms = highlightTerms
        self.textVersionIntent = textVersionIntent
        self.presentingMode = presentingMode
    }
}
