import java.util.Properties
import java.net.URLEncoder
import java.nio.charset.StandardCharsets

plugins {
    id("com.android.application")
    // Apply Flutter after AGP, which provides built-in Kotlin.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.busystack.busymax"
    compileSdk = 37
    buildToolsVersion = "37.0.0"
    ndkVersion = flutter.ndkVersion

    buildFeatures {
        resValues = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    val publicConfig = Properties()
    val publicConfigFile = rootProject.file("busymax.android.properties")
    if (publicConfigFile.isFile) {
        publicConfigFile.inputStream().use(publicConfig::load)
    }
    val msalClientId = publicConfig.getProperty("microsoft.clientId", "").trim()
    val msalAuthorityTenant = publicConfig.getProperty("microsoft.authorityTenant", "common").trim()
    val msalSignatureHash = publicConfig.getProperty("microsoft.signatureHash", "busymax-not-configured").trim()
    val generatedBusyMaxResources = layout.buildDirectory
        .dir("generated/busymax/res")
        .get()
        .asFile
    sourceSets.getByName("main").res.directories.add(generatedBusyMaxResources.path)

    val signingProperties = Properties()
    val signingPropertiesFile = rootProject.file("key.properties")
    val testSigning = providers.gradleProperty("busymaxTestSigning").orNull == "true"
    val useProductionSigning = !testSigning && signingPropertiesFile.isFile
    if (useProductionSigning) {
        signingPropertiesFile.inputStream().use(signingProperties::load)
    }

    signingConfigs {
        if (useProductionSigning) {
            create("release") {
                storeFile = file(signingProperties.getProperty("storeFile"))
                storePassword = signingProperties.getProperty("storePassword")
                keyAlias = signingProperties.getProperty("keyAlias")
                keyPassword = signingProperties.getProperty("keyPassword")
            }
        }
    }

    defaultConfig {
        // Keep real device QA isolated from the installed user's app/data.
        // This opt-in is accepted only with the existing explicit test signer.
        val nextcloudQa = providers.gradleProperty("busymaxNextcloudQa").orNull == "true"
        val caldavQa = providers.gradleProperty("busymaxCalDavQa").orNull == "true"
        check(!(nextcloudQa && caldavQa)) { "Select one isolated QA package" }
        check(!(nextcloudQa || caldavQa) || testSigning) {
            "DAV QA requires busymaxTestSigning=true"
        }
        applicationId = when {
            nextcloudQa -> "io.busystack.busymax.nextcloudqa"
            caldavQa -> "io.busystack.busymax.caldavqa"
            else -> "io.busystack.busymax"
        }
        minSdk = 24
        targetSdk = 37
        // Android requires a monotonic package code. For split APKs, Flutter
        // adds 1000 * ABI_VERSION to this base code.
        // (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = 14
        versionName = flutter.versionName
        manifestPlaceholders["busymaxMsalRedirectHost"] = applicationId!!
        manifestPlaceholders["busymaxMsalSignatureHash"] = msalSignatureHash
        resValue("string", "busymax_msal_signature_hash", msalSignatureHash)
        resValue("string", "busymax_msal_client_id", msalClientId)
        resValue("string", "busymax_msal_authority_tenant", msalAuthorityTenant)
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = when {
                testSigning -> signingConfigs.getByName("debug")
                useProductionSigning -> signingConfigs.getByName("release")
                else -> null
            }
        }
    }
}

val generateBusyMaxAndroidConfiguration = tasks.register("generateBusyMaxAndroidConfiguration") {
    val clientId = providers.provider {
        val properties = Properties()
        val file = rootProject.file("busymax.android.properties")
        if (file.isFile) file.inputStream().use(properties::load)
        properties.getProperty("microsoft.clientId", "").trim()
    }
    val tenant = providers.provider {
        val properties = Properties()
        val file = rootProject.file("busymax.android.properties")
        if (file.isFile) file.inputStream().use(properties::load)
        properties.getProperty("microsoft.authorityTenant", "common").trim()
    }
    val signature = providers.provider {
        val properties = Properties()
        val file = rootProject.file("busymax.android.properties")
        if (file.isFile) file.inputStream().use(properties::load)
        properties.getProperty("microsoft.signatureHash", "").trim()
    }
    val outputDirectory = layout.buildDirectory.dir("generated/busymax/res/raw")
    inputs.property("microsoftClientId", clientId)
    inputs.property("microsoftAuthorityTenant", tenant)
    inputs.property("microsoftSignatureHash", signature)
    outputs.dir(outputDirectory)
    doLast {
        val output = outputDirectory.get().file("busymax_msal_config.json").asFile
        output.delete()
        if (clientId.get().isNotEmpty() && signature.get().isNotEmpty()) {
            output.parentFile.mkdirs()
            val encodedSignature = URLEncoder.encode(
                signature.get(),
                StandardCharsets.UTF_8,
            )
            output.writeText(
                """{
  "client_id": "${clientId.get()}",
  "redirect_uri": "msauth://io.busystack.busymax/$encodedSignature",
  "authorization_user_agent": "BROWSER",
  "account_mode": "MULTIPLE",
  "broker_redirect_uri_registered": false,
  "logging": {"pii_enabled": false, "log_level": "WARNING"},
  "authorities": [{
    "type": "AAD",
    "audience": {
      "type": "AzureADandPersonalMicrosoftAccount",
      "tenant_id": "${tenant.get()}"
    },
    "default": true
  }]
}
""",
            )
        }
    }
}

tasks.named("preBuild").configure {
    dependsOn(generateBusyMaxAndroidConfiguration)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
