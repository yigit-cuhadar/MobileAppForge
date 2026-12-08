plugins {
    kotlin("jvm") version "2.4.20"
}

repositories {
    mavenCentral()
}

kotlin {
    sourceSets {
        main {
            kotlin.srcDir("../src/main/kotlin/dev/mobileappforge/forge_night_capture/core")
        }
    }
}

dependencies {
    testImplementation(kotlin("test-junit"))
}

tasks.test {
    // The epoch fixture every implementation of the package must match.
    systemProperty("fixtures", file("../../test/fixtures").absolutePath)
}
