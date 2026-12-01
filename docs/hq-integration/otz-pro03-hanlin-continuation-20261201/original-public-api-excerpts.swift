public func continueInteraction(_ request: HanlinHostInteractionRequest, messages: [HanlinAISDKMessage],
                                    modelReference: HanlinModelReference, maxSteps: Int? = nil,
                                    systemPrompt: String? = nil,
                                    structuredResponse: HanlinNativeStructuredResponse? = nil,
                                    presentationReference: String? = nil,
                                    transport: HanlinAISDKTurnTransport? = nil) async throws -> AsyncThrowingStream<HanlinAgentEvent, Error> {
        guard let source = interactions else { throw HanlinHostError.unsupportedProviderCapability }
        guard interactionRequests.insert(request.requestID).inserted else { throw HanlinHostError.duplicateInvocation }
        try await requireInteraction(request.origin)
        guard !request.actionID.isEmpty, request.actionID.utf8.count <= 512,
              try request.arguments.canonicalJSONData().count <= 1_048_576 else { throw HanlinHostError.invalidArguments }
        let prepared = try await source.prepareInteraction(request)
        try await requireInteraction(request.origin)
        guard !prepared.userMessage.isEmpty, prepared.userMessage.utf8.count <= 1_048_576 else { throw HanlinHostError.invalidArguments }
        return try await startStream(messages: messages + [.init(role: .user, text: prepared.userMessage)], systemPrompt: systemPrompt,
            modelReference: modelReference, maxSteps: maxSteps, interactionOrigin: request.origin,
            structuredResponse: structuredResponse, presentationReference: presentationReference, transport: transport)
    }

public func admitInlinePresentation(_ origin: HanlinHostInteractionOrigin) throws {
        guard !invalidated, origin.session == identity, completedLiveRuns.contains(origin.runID),
              entries.contains(where: { entry in
                  guard entry.runID == origin.runID else { return false }
                  if case .text = entry.payload { return true }
                  if case .structuredPart = entry.payload { return true }
                  return false
              }) else { throw HanlinHostError.staleContext }
        observedInteractionOrigins.insert(origin)
        interactionOrigins.insert(origin)
    }
