// This file is part of Spooky View for Mac. Copyright (c) 2026 Spooky View for
// Mac contributors. SPDX-License-Identifier: GPL-3.0-or-later

import Testing
@testable import SpookyCore

@Suite struct PermissionLogicTests {
    @Test func conclusiveProbeOverridesTheTrustedFlag() {
        #expect(PermissionLogic.accessibilityGranted(trustedFlag: false, probe: .works))
        #expect(!PermissionLogic.accessibilityGranted(trustedFlag: true, probe: .denied))
    }

    @Test func inconclusiveProbeFallsBackToTheFlag() {
        #expect(PermissionLogic.accessibilityGranted(trustedFlag: true, probe: .inconclusive))
        #expect(!PermissionLogic.accessibilityGranted(trustedFlag: false, probe: .inconclusive))
    }

    @Test func menuItemIsHiddenOnlyWhenBothAreGranted() {
        #expect(!PermissionLogic.showPermissionsMenuItem(screenRecordingGranted: true, accessibilityGranted: true))
        #expect(PermissionLogic.showPermissionsMenuItem(screenRecordingGranted: true, accessibilityGranted: false))
        #expect(PermissionLogic.showPermissionsMenuItem(screenRecordingGranted: false, accessibilityGranted: true))
        #expect(PermissionLogic.showPermissionsMenuItem(screenRecordingGranted: false, accessibilityGranted: false))
    }

    @Test func tccutilArgumentsTargetOnlyThisBundle() {
        #expect(PermissionLogic.tccutilResetArguments(service: .accessibility, bundleID: "org.spookyviewformac.SpookyView")
                == ["reset", "Accessibility", "org.spookyviewformac.SpookyView"])
    }

    @Test func tccutilRejectsBadBundleIDs() {
        for bad in ["", "a b", "org.x;rm -rf /", "-a", ".hidden", "é.app"] {
            #expect(PermissionLogic.tccutilResetArguments(service: .accessibility, bundleID: bad) == nil, "\(bad)")
        }
    }
}
