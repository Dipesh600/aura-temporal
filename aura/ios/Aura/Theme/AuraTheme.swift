import SwiftUI

/// Aura Design System - Glassmorphism + Liquid Glass aesthetics
/// Spring physics animations: f(t) = e^{-ζω_n t} cos(ω_d t + φ)

// MARK: - Color Palette

extension Color {
    
    // Primary Gradient Colors
    static let auraPrimary = Color(hex: "667EEA")
    static let auraSecondary = Color(hex: "764BA2")
    
    // Accent Colors
    static let auraAccent = Color(hex: "FF6B6B")
    static let auraAccentSecondary = Color(hex: "FF8E53")
    
    // Background Colors
    static let auraBackground = Color(hex: "1a1a2e")
    static let auraCardBackground = Color.white.opacity(0.1)
    
    // Text Colors
    static let auraTextPrimary = Color.white
    static let auraTextSecondary = Color.white.opacity(0.8)
    static let auraTextTertiary = Color.white.opacity(0.6)
    
    // Status Colors
    static let auraSuccess = Color(hex: "4CAF50")
    static let auraWarning = Color(hex: "FF9800")
    static let auraError = Color(hex: "F44336")
    static let auraInfo = Color(hex: "2196F3")
}

// MARK: - Gradients

struct AuraGradients {
    
    static var primaryBackground: LinearGradient {
        LinearGradient(
            colors: [.auraPrimary, .auraSecondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [.auraAccent, .auraAccentSecondary],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    static var cardGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.15),
                Color.white.opacity(0.05)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
    
    static var glassOverlay: LinearGradient {
        LinearGradient(
            colors: [
                Color.white.opacity(0.25),
                Color.white.opacity(0.05)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

// MARK: - Typography

struct AuraTypography {
    
    static let displayLarge = Font.system(size: 57, weight: .bold, design: .default)
    static let displayMedium = Font.system(size: 45, weight: .bold, design: .default)
    static let displaySmall = Font.system(size: 36, weight: .bold, design: .default)
    
    static let headlineLarge = Font.system(size: 32, weight: .bold, design: .default)
    static let headlineMedium = Font.system(size: 28, weight: .semibold, design: .default)
    static let headlineSmall = Font.system(size: 24, weight: .semibold, design: .default)
    
    static let titleLarge = Font.system(size: 22, weight: .semibold, design: .default)
    static let titleMedium = Font.system(size: 16, weight: .semibold, design: .default)
    static let titleSmall = Font.system(size: 14, weight: .semibold, design: .default)
    
    static let bodyLarge = Font.system(size: 16, weight: .regular, design: .default)
    static let bodyMedium = Font.system(size: 14, weight: .regular, design: .default)
    static let bodySmall = Font.system(size: 12, weight: .regular, design: .default)
    
    static let labelLarge = Font.system(size: 14, weight: .medium, design: .default)
    static let labelMedium = Font.system(size: 12, weight: .medium, design: .default)
    static let labelSmall = Font.system(size: 11, weight: .medium, design: .default)
}

// MARK: - Shapes

struct AuraShapes {
    static let extraSmall = RoundedRectangle(cornerRadius: 4)
    static let small = RoundedRectangle(cornerRadius: 8)
    static let medium = RoundedRectangle(cornerRadius: 12)
    static let large = RoundedRectangle(cornerRadius: 16)
    static let extraLarge = RoundedRectangle(cornerRadius: 28)
}

// MARK: - Animations

struct AuraAnimations {
    
    /// Liquid Glass spring animation
    /// f(t) = e^{-ζω_n t} cos(ω_d t + φ)
    /// ζ (zeta) = damping ratio ≈ 0.7
    /// ω_n = natural frequency
    static let liquidGlass = Animation.spring(
        response: 0.5,
        dampingFraction: 0.7,
        blendDuration: 0
    )
    
    static let bouncy = Animation.spring(
        response: 0.4,
        dampingFraction: 0.6,
        blendDuration: 0
    )
    
    static let smooth = Animation.easeInOut(duration: 0.3)
    
    static let quick = Animation.easeOut(duration: 0.2)
    
    /// Staggered animation for lists
    static func staggered(index: Int) -> Animation {
        .spring(response: 0.5, dampingFraction: 0.7)
            .delay(Double(index) * 0.05)
    }
}

// MARK: - View Modifiers

struct GlassmorphismModifier: ViewModifier {
    var cornerRadius: CGFloat = 16
    var blur: CGFloat = 10
    var opacity: CGFloat = 0.1
    
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                    .background(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(Color.white.opacity(opacity))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(Color.white.opacity(0.2), lineWidth: 1)
            )
    }
}

extension View {
    func glassmorphism(
        cornerRadius: CGFloat = 16,
        blur: CGFloat = 10,
        opacity: CGFloat = 0.1
    ) -> some View {
        modifier(GlassmorphismModifier(
            cornerRadius: cornerRadius,
            blur: blur,
            opacity: opacity
        ))
    }
}

// MARK: - Card Styles

struct GlassCard<Content: View>: View {
    let content: Content
    var padding: CGFloat = 16
    var cornerRadius: CGFloat = 16
    
    init(
        padding: CGFloat = 16,
        cornerRadius: CGFloat = 16,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
        self.padding = padding
        self.cornerRadius = cornerRadius
    }
    
    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.ultraThinMaterial)
                    .background(
                        RoundedRectangle(cornerRadius: cornerRadius)
                            .fill(Color.white.opacity(0.1))
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.3),
                                Color.white.opacity(0.1)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

// MARK: - Button Styles

struct AuraPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(AuraGradients.accentGradient)
                    .shadow(color: .auraAccent.opacity(0.4), radius: 8, x: 0, y: 4)
            )
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(AuraAnimations.quick, value: configuration.isPressed)
    }
}

struct AuraSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.white.opacity(0.3), lineWidth: 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(AuraAnimations.quick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == AuraPrimaryButtonStyle {
    static var auraPrimary: AuraPrimaryButtonStyle { AuraPrimaryButtonStyle() }
}

extension ButtonStyle where Self == AuraSecondaryButtonStyle {
    static var auraSecondary: AuraSecondaryButtonStyle { AuraSecondaryButtonStyle() }
}

// MARK: - Shadows

extension View {
    func auraShadow(color: Color = .black, opacity: Double = 0.2, radius: CGFloat = 10, y: CGFloat = 5) -> some View {
        shadow(color: color.opacity(opacity), radius: radius, x: 0, y: y)
    }
}

// MARK: - Haptics

struct AuraHaptics {
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.impactOccurred()
    }
    
    static func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(type)
    }
    
    static func selection() {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()
    }
}

// MARK: - Preview

struct AuraTheme_Previews: PreviewProvider {
    static var previews: some View {
        ZStack {
            AuraGradients.primaryBackground
                .ignoresSafeArea()
            
            VStack(spacing: 20) {
                Text("Aura Design System")
                    .font(AuraTypography.headlineLarge)
                    .foregroundColor(.auraTextPrimary)
                
                GlassCard {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Glassmorphism Card")
                            .font(AuraTypography.titleMedium)
                            .foregroundColor(.white)
                        
                        Text("This is an example of the glass effect.")
                            .font(AuraTypography.bodyMedium)
                            .foregroundColor(.auraTextSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                
                Button("Primary Button") {}
                    .buttonStyle(.auraPrimary)
                
                Button("Secondary Button") {}
                    .buttonStyle(.auraSecondary)
            }
            .padding()
        }
    }
}