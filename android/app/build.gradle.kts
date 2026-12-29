import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
}

val testAdmobAppId = "ca-app-pub-3940256099942544~3347511713"
val flavorToChannel = mapOf(
    "googlePlay" to "google_play",
    "rustore" to "rustore",
    "appGallery" to "appgallery",
)

fun decodeDartDefines(raw: String?): MutableMap<String, String> {
    val result = mutableMapOf<String, String>()
    if (raw.isNullOrBlank()) return result
    for (entry in raw.split(",")) {
        val trimmed = entry.trim()
        if (trimmed.isEmpty()) continue
        val decoded = try {
            String(Base64.getDecoder().decode(trimmed), Charsets.UTF_8)
        } catch (_: IllegalArgumentException) {
            continue
        }
        val eqIndex = decoded.indexOf('=')
        if (eqIndex > 0) {
            result[decoded.substring(0, eqIndex)] = decoded.substring(eqIndex + 1)
        }
    }
    return result
}

fun encodeDartDefines(defines: Map<String, String>): String =
    defines.entries.joinToString(",") { (k, v) ->
        Base64.getEncoder().encodeToString("$k=$v".toByteArray(Charsets.UTF_8))
    }

fun resolveConfigValue(
    key: String,
    project: org.gradle.api.Project,
    dartDefines: Map<String, String>,
): String =
    ((project.findProperty(key) as String?)
        ?: System.getenv(key)
        ?: dartDefines[key]
        ?: "").trim()

fun detectRequestedFlavors(taskNames: List<String>): Set<String> {
    val matched = mutableSetOf<String>()
    for (taskName in taskNames) {
        val lower = taskName.lowercase()
        for (flavor in flavorToChannel.keys) {
            if (lower.contains(flavor.lowercase())) {
                matched.add(flavor)
            }
        }
    }
    return matched
}

val requestedTasks = gradle.startParameter.taskNames
val requestedFlavors = detectRequestedFlavors(requestedTasks)
val isReleaseBuild = requestedTasks.any { it.contains("release", ignoreCase = true) }

val rawDartDefines = project.findProperty("dart-defines") as String?
val dartDefines = decodeDartDefines(rawDartDefines)

// Автосвязка флавора с STORE_CHANNEL и fail-fast проверка конфликта с --dart-define.
if (requestedFlavors.size == 1) {
    val activeFlavor = requestedFlavors.first()
    val expectedChannel = flavorToChannel.getValue(activeFlavor)
    val explicitChannel = dartDefines["STORE_CHANNEL"]?.trim()
    if (!explicitChannel.isNullOrEmpty() && !explicitChannel.equals(expectedChannel, ignoreCase = true)) {
        throw GradleException(
            "STORE_CHANNEL conflict: flavor '$activeFlavor' requires STORE_CHANNEL=$expectedChannel, " +
                "but --dart-define=STORE_CHANNEL=$explicitChannel was provided."
        )
    }
    if (explicitChannel.isNullOrEmpty()) {
        dartDefines["STORE_CHANNEL"] = expectedChannel
        project.extensions.extraProperties.set("dart-defines", encodeDartDefines(dartDefines))
    }
}

val billingEnabled = (dartDefines["BILLING_ENABLED"] ?: "false").equals("true", ignoreCase = true)
val admobAppIdValue = resolveConfigValue("ADMOB_APP_ID", project, dartDefines)
val rustoreConsoleAppIdValue = resolveConfigValue("RUSTORE_CONSOLE_APP_ID", project, dartDefines)
val revenueCatAndroidKeyValue = resolveConfigValue("REVENUECAT_ANDROID_KEY", project, dartDefines)

// Читаем key.properties и проверяем наличие файла хранилища ключей.
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val requiredKeyProps = listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
val configuredStoreFile = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
val keystoreFile = if (configuredStoreFile.isNotEmpty()) file(configuredStoreFile) else null
val hasValidKeystore = keystorePropertiesFile.exists() &&
    requiredKeyProps.all { !keystoreProperties.getProperty(it)?.trim().isNullOrEmpty() } &&
    keystoreFile != null &&
    keystoreFile.exists()

fun validateReleaseRequirements(flavors: Set<String>) {
    if (!hasValidKeystore) {
        throw GradleException(
            "Release build requires valid android/key.properties " +
                "(storeFile, storePassword, keyAlias, keyPassword) and an existing keystore file. " +
                "Fallback to debug signing is forbidden."
        )
    }

    val targets = if (flavors.isEmpty()) flavorToChannel.keys else flavors
    if ("googlePlay" in targets) {
        if (admobAppIdValue == testAdmobAppId) {
            throw GradleException(
                "Test AdMob App ID ($testAdmobAppId) is forbidden in release builds. " +
                    "Provide a production ADMOB_APP_ID."
            )
        }
        if (billingEnabled) {
            if (revenueCatAndroidKeyValue.isEmpty()) {
                throw GradleException(
                    "BILLING_ENABLED=true for googlePlay release requires REVENUECAT_ANDROID_KEY."
                )
            }
            if (admobAppIdValue.isEmpty()) {
                throw GradleException(
                    "BILLING_ENABLED=true for googlePlay release requires a production ADMOB_APP_ID."
                )
            }
        }
    }
    if ("rustore" in targets && billingEnabled) {
        if (rustoreConsoleAppIdValue.isEmpty()) {
            throw GradleException(
                "BILLING_ENABLED=true for rustore release requires RUSTORE_CONSOLE_APP_ID."
            )
        }
    }
}

if (isReleaseBuild) {
    validateReleaseRequirements(requestedFlavors)
}

gradle.taskGraph.whenReady {
    val releaseGraphTasks = allTasks.filter {
        it.name.contains("Release", ignoreCase = true) &&
            (it.name.startsWith("assemble") || it.name.startsWith("bundle") || it.name.startsWith("package"))
    }
    if (releaseGraphTasks.isNotEmpty()) {
        val graphFlavors = detectRequestedFlavors(releaseGraphTasks.map { it.name })
        validateReleaseRequirements(graphFlavors)
    }
}

android {
    namespace = "com.fitstreak.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "com.fitstreak.app"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // По умолчанию пусто, чтобы тестовый AdMob App ID никогда не попадал в release или non-Play манифесты.
        manifestPlaceholders["admobAppId"] = ""
        manifestPlaceholders["rustoreConsoleAppId"] = rustoreConsoleAppIdValue
        manifestPlaceholders["rustorePayScheme"] = "fitstreakpay"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    if (hasValidKeystore) {
        signingConfigs {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias").trim()
                keyPassword = keystoreProperties.getProperty("keyPassword").trim()
                storeFile = keystoreFile!!
                storePassword = keystoreProperties.getProperty("storePassword").trim()
            }
        }
    }

    flavorDimensions += "store"
    productFlavors {
        create("googlePlay") {
            dimension = "store"
            isDefault = true
            manifestPlaceholders["admobAppId"] = if (isReleaseBuild) {
                admobAppIdValue
            } else {
                admobAppIdValue.ifEmpty { testAdmobAppId }
            }
        }
        create("rustore") {
            dimension = "store"
            minSdk = 24
        }
        create("appGallery") {
            dimension = "store"
        }
    }

    sourceSets {
        getByName("googlePlay") {
            java.srcDirs("src/googlePlay/kotlin", "src/iconSkins/kotlin")
            res.srcDirs("src/googlePlay/res", "src/iconSkins/res")
        }
        getByName("rustore") {
            java.srcDirs("src/rustore/kotlin", "src/iconSkins/kotlin")
            res.srcDirs("src/rustore/res", "src/iconSkins/res")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // Fallback на debug-подпись жёстко запрещён; при отсутствии ключа validateReleaseRequirements() завершит сборку ошибкой.
            if (hasValidKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

androidComponents {
    onVariants(selector().withFlavor("store" to "rustore")) { variant ->
        variant.sources.manifests.addStaticManifestFile("src/iconSkins/AndroidManifest.xml")
    }
    onVariants(selector().withFlavor("store" to "googlePlay")) { variant ->
        variant.sources.manifests.addStaticManifestFile("src/iconSkins/AndroidManifest.xml")
    }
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("androidx.work:work-runtime-ktx:2.11.2")
    "rustoreImplementation"("ru.rustore.sdk:pay:11.2.0")
    testImplementation("junit:junit:4.12")
    testImplementation("org.json:json:20180813")
    androidTestImplementation("androidx.test:runner:1.3.0")
    androidTestImplementation("androidx.test:rules:1.2.0")
}
