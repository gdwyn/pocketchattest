import SwiftUI

struct Message: Identifiable, Equatable {
    let id = UUID()
    let role: Role
    var content: String
    var isStreaming: Bool = false
    
    enum Role {
        case user, assistant
    }
}


struct ExchangeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value += nextValue()
    }
}

struct AgentChatView: View {
    @State private var messages: [Message] = [
        Message(role: .assistant, content: "Hello! I'm Pocket. What would you like to build today?")
    ]
    @State private var inputText: String = ""
    @State private var fullContainerHeight: CGFloat = 0
    @State private var safeContainerHeight: CGFloat = 0
    @State private var latestExchangeHeight: CGFloat = 0
    
    @State private var isStreaming: Bool = false
    @State private var pendingScrollId: UUID? = nil
    
    @Namespace private var flySpace
    @State private var flyingMessageId: UUID? = nil
    @State private var shouldShowBlankSize: Bool = false
    @FocusState private var isInputFieldFocused: Bool
    
    var latestExchangeIndices: [Int] {
        guard let lastUserIdx = messages.lastIndex(where: { $0.role == .user }) else {
            return Array(0..<messages.count)
        }
        return Array(lastUserIdx..<messages.count)
    }
    
    let topMargin: CGFloat = 60
    let bottomMargin: CGFloat = 90
    
    var keyboardHeight: CGFloat {
        max(0, fullContainerHeight - safeContainerHeight)
    }
    
    var blankSize: CGFloat {
        guard shouldShowBlankSize else { return 0 }
        
        let spacing: CGFloat = 16
        let numMessagesInExchange = max(1, latestExchangeIndices.count)
        let totalSpacing = CGFloat(numMessagesInExchange - 1) * spacing
        let totalHeight = latestExchangeHeight + totalSpacing
        
        return max(0, fullContainerHeight - topMargin - bottomMargin - totalHeight)
    }
    
    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            
            // Measure safe height (shrinks when keyboard appears)
            GeometryReader { geo in
                Color.clear
                    .onAppear { safeContainerHeight = geo.size.height }
                    .onChange(of: geo.size.height) { _, newHeight in safeContainerHeight = newHeight }
            }
            
            // Measure full height (ignores keyboard)
            GeometryReader { geo in
                Color.clear
                    .onAppear { fullContainerHeight = geo.size.height }
                    .onChange(of: geo.size.height) { _, newHeight in fullContainerHeight = newHeight }
            }
            .ignoresSafeArea(.keyboard)
            
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
                            MessageBubble(message: message)
                                .id(message.id)
                                .scaleEffect(flyingMessageId == message.id ? 0.2 : 1.0, anchor: .center)
                                .opacity(flyingMessageId == message.id ? 0.0 : 1.0)
                                .matchedGeometryEffect(
                                    id: flyingMessageId == message.id ? "sendButton" : message.id.uuidString,
                                    in: flySpace,
                                    properties: .position,
                                    anchor: .center,
                                    isSource: false
                                )
                                .transition(message.role == .assistant ? .asymmetric(insertion: .opacity.combined(with: .move(edge: .bottom)), removal: .opacity) : .identity)
                                .background(
                                    GeometryReader { geo in
                                        if latestExchangeIndices.contains(index) {
                                            Color.clear.preference(key: ExchangeHeightKey.self, value: geo.size.height)
                                        } else {
                                            Color.clear
                                        }
                                    }
                                )
                        }
                        
                        // Blank Size Spacer
                        Color.clear
                            .frame(height: blankSize)
                            .id("blankSize")
                            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: blankSize)
                    }
                    .padding(.horizontal)
                }
                .scrollDismissesKeyboard(.immediately)
                .contentMargins(.top, topMargin, for: .scrollContent)
                .contentMargins(.bottom, bottomMargin, for: .scrollContent)
                .onChange(of: pendingScrollId) { _, id in
                    // Only scroll if we have a valid ID set
                    if let id = id {
                        // Delay scroll slightly to ensure the blankSize spacer has fully expanded
                        // in the layout engine after the preference change.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                                proxy.scrollTo(id, anchor: .top)
                            }
                            pendingScrollId = nil
                        }
                    }
                }
                .onChange(of: isInputFieldFocused) { _, isFocused in
                    if isFocused {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
                            withAnimation(.smooth(duration: 0.25)) {
                                proxy.scrollTo("blankSize", anchor: .bottom)
                            }
                        }
                    }
                }
            }
            .onPreferenceChange(ExchangeHeightKey.self) { height in
                latestExchangeHeight = height
            }
            .onChange(of: keyboardHeight) { _, height in
                if height < 10 {
                    shouldShowBlankSize = false
                }
            }
            
            // Header (Floating at Top)
            VStack {
                HStack {
                    Button(action: {}) {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    Button(action: {}) {
                        Image(systemName: "play")
                            .font(.system(size: 20))
                            .foregroundColor(.white)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 16)
                .padding(.bottom, 24)
                .background(
                    LinearGradient(gradient: Gradient(colors: [.black, .black, .black.opacity(0.8), .clear]), startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .top)
                )
            }
            
            // Input Area (Floating at Bottom)
            VStack {
                Spacer()
                
                HStack(alignment: .bottom, spacing: 12) {
                    Button(action: {}) {
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .regular))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(Color(white: 0.15))
                            .clipShape(Circle())
                    }
                    
                    TextField("Ask Pocket...", text: $inputText, axis: .vertical)
                        .focused($isInputFieldFocused)
                        .lineLimit(1...5)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 40)
                        .background(Color(white: 0.15))
                        .cornerRadius(20)
                        .foregroundColor(.white)
                        .tint(.white)
                    
                    Button(action: {
                        if isStreaming {
                            // Stop stream
                        } else {
                            sendMessage()
                        }
                    }) {
                        if isStreaming {
                            Image(systemName: "square.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.black)
                                .frame(width: 40, height: 40)
                                .background(Color.white)
                                .clipShape(Circle())
                        } else if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.black)
                                .frame(width: 40, height: 40)
                                .background(Color.white)
                                .clipShape(Circle())
                        } else {
                            Image(systemName: "mic")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white)
                                .frame(width: 40, height: 40)
                                .background(Color(white: 0.15))
                                .clipShape(Circle())
                        }
                    }
                    .matchedGeometryEffect(id: "sendButton", in: flySpace, isSource: true)
                    .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isStreaming)
                }
                .padding(.horizontal)
                .padding(.top, 40)
                .padding(.bottom, 8)
                .background(
                    LinearGradient(gradient: Gradient(colors: [.clear, .black.opacity(0.8), .black, .black]), startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea(edges: .bottom)
                )
                .animation(.easeInOut(duration: 0.2), value: inputText.isEmpty)
                .animation(.easeInOut(duration: 0.2), value: isStreaming)
            }
        }
        .colorScheme(.dark)
        .fontDesign(.rounded)
    }
    
    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        
        inputText = ""
        
        let userMessage = Message(role: .user, content: text)
        
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            messages.append(userMessage)
            flyingMessageId = userMessage.id
            shouldShowBlankSize = true
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) {
                flyingMessageId = nil
            }
        }
        
        // Trigger scroll update immediately
        pendingScrollId = userMessage.id
        
        // Delay assistant message slightly
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                isStreaming = true
                let assistantMessage = Message(role: .assistant, content: "", isStreaming: true)
                messages.append(assistantMessage)
            }
            
            let responses = [
                "Sure, I can help with that! Let's get started on building the SwiftUI layout you requested.",
                "That's a great idea. We can easily implement this using modern SwiftUI components and state management.",
                "Building this UI will be really rewarding! Notice how the user message stays perfectly pinned to the top of the chat as this content streams in."
            ]
            let randomResponse = responses.randomElement() ?? responses[0]
            simulateStreaming(fullText: randomResponse)
        }
    }
    
    private func simulateStreaming(fullText: String) {
        let words = fullText.split(separator: " ")
        var currentIndex = 0
        
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { timer in
            guard currentIndex < words.count else {
                timer.invalidate()
                withAnimation {
                    isStreaming = false
                    if let lastIndex = messages.indices.last {
                        messages[lastIndex].isStreaming = false
                    }
                }
                return
            }
            
            if let lastIndex = messages.indices.last {
                messages[lastIndex].content += (currentIndex == 0 ? "" : " ") + String(words[currentIndex])
            }
            currentIndex += 1
        }
    }
}

struct MessageBubble: View {
    let message: Message
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if message.role == .user {
                Spacer(minLength: 40)
                Text(message.content)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color(white: 0.15))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
            } else {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "brain")
                        .foregroundColor(.gray)
                        .font(.system(size: 16))
                        .padding(.top, 2)
                    
                    VStack(alignment: .leading, spacing: 8) {
                        if message.isStreaming && message.content.isEmpty {
                            Text("Thinking")
                                .foregroundColor(.gray)
                                .fontWeight(.semibold)
                        } else {
                            Text(message.content)
                                .foregroundColor(.white)
                        }
                    }
                    Spacer(minLength: 40)
                }
            }
        }
    }
}


struct AgentChatView_Previews: PreviewProvider {
    static var previews: some View {
        AgentChatView()
    }
}
