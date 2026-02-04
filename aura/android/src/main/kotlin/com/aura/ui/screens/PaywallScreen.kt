package com.aura.ui.screens

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.aura.billing.RevenueCatManager
import com.aura.domain.model.BillingPeriod
import com.aura.domain.model.ProductIds
import com.aura.domain.model.SubscriptionProduct
import com.aura.domain.model.SubscriptionTier
import kotlinx.coroutines.launch

/**
 * Paywall screen for subscription purchases.
 * Displays available plans and handles purchase flow.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PaywallScreen(
    onDismiss: () -> Unit,
    onPurchaseComplete: () -> Unit
) {
    val revenueCat = remember { RevenueCatManager.getInstance() }
    val scope = rememberCoroutineScope()
    val snackbarHostState = remember { SnackbarHostState() }
    
    val subscriptionStatus by revenueCat.subscriptionStatus.collectAsState()
    val offerings by revenueCat.offerings.collectAsState()
    val isLoading by revenueCat.isLoading.collectAsState()
    val error by revenueCat.error.collectAsState()
    
    var selectedProductId by remember { mutableStateOf<String?>(null) }
    var selectedTier by remember { mutableStateOf(SubscriptionTier.PRO) }
    var selectedPeriod by remember { mutableStateOf(BillingPeriod.YEARLY) }
    
    // Fetch offerings on launch
    LaunchedEffect(Unit) {
        revenueCat.fetchOfferings()
    }
    
    // Handle errors
    LaunchedEffect(error) {
        error?.let {
            snackbarHostState.showSnackbar(it)
            revenueCat.clearError()
        }
    }
    
    // Get products for selected tier
    val products = offerings?.products?.filter { it.tier == selectedTier } ?: emptyList()
    val selectedProduct = products.find { 
        it.billingPeriod == selectedPeriod 
    } ?: products.firstOrNull()
    
    LaunchedEffect(selectedProduct) {
        selectedProductId = selectedProduct?.id
    }
    
    Scaffold(
        topBar = {
            TopAppBar(
                title = { },
                navigationIcon = {
                    IconButton(onClick = onDismiss) {
                        Icon(
                            imageVector = Icons.Default.Close,
                            contentDescription = "Close"
                        )
                    }
                },
                actions = {
                    TextButton(onClick = {
                        scope.launch {
                            val result = revenueCat.restorePurchases()
                            result.onSuccess { status ->
                                if (status.isActive) {
                                    snackbarHostState.showSnackbar("Purchases restored!")
                                    onPurchaseComplete()
                                } else {
                                    snackbarHostState.showSnackbar("No active subscription found")
                                }
                            }
                        }
                    }) {
                        Text("Restore")
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = Color.Transparent
                )
            )
        },
        snackbarHost = { SnackbarHost(snackbarHostState) }
    ) { paddingValues ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            MaterialTheme.colorScheme.primary.copy(alpha = 0.1f),
                            MaterialTheme.colorScheme.surface
                        )
                    )
                )
                .padding(paddingValues)
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 24.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Spacer(modifier = Modifier.height(16.dp))
                
                // Header
                PaywallHeader()
                
                Spacer(modifier = Modifier.height(32.dp))
                
                // Tier selector
                TierSelector(
                    selectedTier = selectedTier,
                    onTierSelected = { selectedTier = it }
                )
                
                Spacer(modifier = Modifier.height(24.dp))
                
                // Features list
                FeaturesList(tier = selectedTier)
                
                Spacer(modifier = Modifier.height(24.dp))
                
                // Plan cards
                if (products.isNotEmpty()) {
                    PlanCards(
                        products = products,
                        selectedProductId = selectedProductId,
                        onProductSelected = { 
                            selectedProductId = it.id
                            selectedPeriod = it.billingPeriod
                        }
                    )
                }
                
                Spacer(modifier = Modifier.height(24.dp))
                
                // Purchase button
                PurchaseButton(
                    product = selectedProduct,
                    isLoading = isLoading,
                    onPurchase = {
                        selectedProductId?.let { productId ->
                            scope.launch {
                                // Note: In real implementation, pass Activity reference
                                // revenueCat.purchase(activity, productId)
                                snackbarHostState.showSnackbar("Purchase flow would start for: $productId")
                            }
                        }
                    }
                )
                
                Spacer(modifier = Modifier.height(16.dp))
                
                // Legal text
                LegalText()
                
                Spacer(modifier = Modifier.height(32.dp))
            }
            
            // Loading overlay
            AnimatedVisibility(
                visible = isLoading,
                enter = fadeIn(),
                exit = fadeOut()
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(Color.Black.copy(alpha = 0.3f)),
                    contentAlignment = Alignment.Center
                ) {
                    CircularProgressIndicator(
                        color = MaterialTheme.colorScheme.primary
                    )
                }
            }
        }
    }
}

@Composable
private fun PaywallHeader() {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Box(
            modifier = Modifier
                .size(80.dp)
                .clip(CircleShape)
                .background(
                    Brush.linearGradient(
                        colors = listOf(
                            MaterialTheme.colorScheme.primary,
                            MaterialTheme.colorScheme.tertiary
                        )
                    )
                ),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Default.Star,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(40.dp)
            )
        }
        
        Spacer(modifier = Modifier.height(16.dp))
        
        Text(
            text = "Unlock Aura Pro",
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            color = MaterialTheme.colorScheme.onSurface
        )
        
        Spacer(modifier = Modifier.height(8.dp))
        
        Text(
            text = "Supercharge your productivity with premium features",
            style = MaterialTheme.typography.bodyLarge,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center
        )
    }
}

@Composable
private fun TierSelector(
    selectedTier: SubscriptionTier,
    onTierSelected: (SubscriptionTier) -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .padding(4.dp),
        horizontalArrangement = Arrangement.SpaceEvenly
    ) {
        TierTab(
            title = "Pro",
            isSelected = selectedTier == SubscriptionTier.PRO,
            onClick = { onTierSelected(SubscriptionTier.PRO) },
            modifier = Modifier.weight(1f)
        )
        TierTab(
            title = "Team",
            isSelected = selectedTier == SubscriptionTier.TEAM,
            onClick = { onTierSelected(SubscriptionTier.TEAM) },
            modifier = Modifier.weight(1f)
        )
    }
}

@Composable
private fun TierTab(
    title: String,
    isSelected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val backgroundColor = if (isSelected) {
        MaterialTheme.colorScheme.primary
    } else {
        Color.Transparent
    }
    
    val textColor = if (isSelected) {
        MaterialTheme.colorScheme.onPrimary
    } else {
        MaterialTheme.colorScheme.onSurfaceVariant
    }
    
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(8.dp))
            .background(backgroundColor)
            .clickable { onClick() }
            .padding(vertical = 12.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.labelLarge,
            fontWeight = if (isSelected) FontWeight.Bold else FontWeight.Medium,
            color = textColor
        )
    }
}

@Composable
private fun FeaturesList(tier: SubscriptionTier) {
    val proFeatures = listOf(
        "Unlimited reminders" to true,
        "Location-based reminders" to true,
        "Recurring reminders (RRULE)" to true,
        "Custom snooze durations" to true,
        "10 device sync" to true,
        "Priority support" to true
    )
    
    val teamFeatures = listOf(
        "Everything in Pro" to true,
        "Team collaboration" to true,
        "Shared reminders" to true,
        "Admin controls" to true,
        "API access" to true,
        "50 device sync" to true
    )
    
    val features = if (tier == SubscriptionTier.TEAM) teamFeatures else proFeatures
    
    Card(
        modifier = Modifier.fillMaxWidth(),
        colors = CardDefaults.cardColors(
            containerColor = MaterialTheme.colorScheme.surface
        ),
        elevation = CardDefaults.cardElevation(defaultElevation = 2.dp)
    ) {
        Column(
            modifier = Modifier.padding(16.dp)
        ) {
            features.forEach { (feature, included) ->
                FeatureRow(
                    feature = feature,
                    included = included
                )
                if (feature != features.last().first) {
                    Spacer(modifier = Modifier.height(12.dp))
                }
            }
        }
    }
}

@Composable
private fun FeatureRow(
    feature: String,
    included: Boolean
) {
    Row(
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            imageVector = if (included) Icons.Default.Check else Icons.Default.Close,
            contentDescription = null,
            tint = if (included) {
                MaterialTheme.colorScheme.primary
            } else {
                MaterialTheme.colorScheme.error
            },
            modifier = Modifier.size(20.dp)
        )
        
        Spacer(modifier = Modifier.width(12.dp))
        
        Text(
            text = feature,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurface
        )
    }
}

@Composable
private fun PlanCards(
    products: List<SubscriptionProduct>,
    selectedProductId: String?,
    onProductSelected: (SubscriptionProduct) -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        products.forEach { product ->
            PlanCard(
                product = product,
                isSelected = product.id == selectedProductId,
                onSelected = { onProductSelected(product) },
                modifier = Modifier.weight(1f)
            )
        }
    }
}

@Composable
private fun PlanCard(
    product: SubscriptionProduct,
    isSelected: Boolean,
    onSelected: () -> Unit,
    modifier: Modifier = Modifier
) {
    val scale by animateFloatAsState(
        targetValue = if (isSelected) 1.02f else 1f,
        animationSpec = tween(200),
        label = "scale"
    )
    
    val isYearly = product.billingPeriod == BillingPeriod.YEARLY
    val savings = if (isYearly) "Save 33%" else null
    
    Card(
        modifier = modifier
            .scale(scale)
            .clickable { onSelected() },
        colors = CardDefaults.cardColors(
            containerColor = if (isSelected) {
                MaterialTheme.colorScheme.primaryContainer
            } else {
                MaterialTheme.colorScheme.surface
            }
        ),
        border = if (isSelected) {
            androidx.compose.foundation.BorderStroke(
                2.dp,
                MaterialTheme.colorScheme.primary
            )
        } else {
            androidx.compose.foundation.BorderStroke(
                1.dp,
                MaterialTheme.colorScheme.outlineVariant
            )
        }
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            // Badge
            if (savings != null) {
                Surface(
                    color = MaterialTheme.colorScheme.tertiary,
                    shape = RoundedCornerShape(4.dp)
                ) {
                    Text(
                        text = savings,
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onTertiary,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                    )
                }
                Spacer(modifier = Modifier.height(8.dp))
            } else {
                Spacer(modifier = Modifier.height(22.dp))
            }
            
            Text(
                text = if (isYearly) "Yearly" else "Monthly",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold
            )
            
            Spacer(modifier = Modifier.height(8.dp))
            
            Text(
                text = product.price,
                style = MaterialTheme.typography.headlineSmall,
                fontWeight = FontWeight.Bold,
                color = MaterialTheme.colorScheme.primary
            )
            
            Text(
                text = if (isYearly) "/year" else "/month",
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            
            if (isYearly) {
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = "${product.pricePerMonth}/mo",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            
            if (product.hasFreeTrial) {
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = "${product.freeTrialDays}-day free trial",
                    style = MaterialTheme.typography.labelSmall,
                    color = MaterialTheme.colorScheme.tertiary,
                    fontWeight = FontWeight.Medium
                )
            }
        }
    }
}

@Composable
private fun PurchaseButton(
    product: SubscriptionProduct?,
    isLoading: Boolean,
    onPurchase: () -> Unit
) {
    Button(
        onClick = onPurchase,
        enabled = product != null && !isLoading,
        modifier = Modifier
            .fillMaxWidth()
            .height(56.dp),
        shape = RoundedCornerShape(16.dp),
        colors = ButtonDefaults.buttonColors(
            containerColor = MaterialTheme.colorScheme.primary
        )
    ) {
        if (isLoading) {
            CircularProgressIndicator(
                color = MaterialTheme.colorScheme.onPrimary,
                modifier = Modifier.size(24.dp),
                strokeWidth = 2.dp
            )
        } else {
            val buttonText = if (product?.hasFreeTrial == true) {
                "Start ${product.freeTrialDays}-Day Free Trial"
            } else {
                "Subscribe Now"
            }
            
            Text(
                text = buttonText,
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.Bold
            )
        }
    }
}

@Composable
private fun LegalText() {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(
            text = "Cancel anytime. Subscription automatically renews unless cancelled at least 24 hours before the end of the current period.",
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
            lineHeight = 16.sp
        )
        
        Spacer(modifier = Modifier.height(8.dp))
        
        Row(
            horizontalArrangement = Arrangement.Center
        ) {
            TextButton(onClick = { /* Open terms */ }) {
                Text(
                    text = "Terms of Service",
                    style = MaterialTheme.typography.bodySmall,
                    textDecoration = TextDecoration.Underline
                )
            }
            
            Text(
                text = "  |  ",
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
            
            TextButton(onClick = { /* Open privacy */ }) {
                Text(
                    text = "Privacy Policy",
                    style = MaterialTheme.typography.bodySmall,
                    textDecoration = TextDecoration.Underline
                )
            }
        }
    }
}