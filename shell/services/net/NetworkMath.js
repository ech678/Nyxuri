.pragma library

function wifiStrengthIcon(strength) {
    const value = Number(strength || 0);
    if (value > 83)
        return "signal_wifi_4_bar";
    if (value > 67)
        return "network_wifi";
    if (value > 50)
        return "network_wifi_3_bar";
    if (value > 33)
        return "network_wifi_2_bar";
    if (value > 17)
        return "network_wifi_1_bar";
    return "signal_wifi_0_bar";
}

function wifiIconName(wiredIcon, state) {
    if (state.wiredConnected)
        return wiredIcon || "lan";
    if (!state.available || !state.wifiEnabled)
        return "signal_wifi_off";
    if (state.wifiConnecting)
        return "signal_wifi_statusbar_not_connected";
    if (!state.wifiConnected)
        return "wifi_find";
    if (state.limitedConnectivity || state.captivePortal)
        return "signal_wifi_bad";
    return wifiStrengthIcon(state.signalStrength);
}

function describeDevice(device, enums) {
    if (!device)
        return {};

    const isWifi = device.type === enums.wifiType;
    return {
        "name": String(device.name || ""),
        "deviceName": String(device.name || ""),
        "address": String(device.address || ""),
        "type": isWifi ? "wifi" : device.type === enums.wiredType ? "wired" : "unknown",
        "connected": !!device.connected,
        "state": enums.connectionState.toString(device.state),
        "managed": !!device.nmManaged,
        "autoconnect": !!device.autoconnect,
        "hasLink": !isWifi && !!device.hasLink,
        "linkSpeed": !isWifi ? Number(device.linkSpeed || 0) : 0,
        "nativeDevice": device,
        "nativeNetwork": !isWifi ? device.network : null
    };
}

function describeWifiNetwork(device, network, state, enums) {
    const securityType = network.security;
    const passwordMatches = state.passwordRequestSsid === String(network.name || "")
        && (state.passwordRequestDeviceName.length === 0 || state.passwordRequestDeviceName === String(device.name || ""));
    return {
        "name": String(network.name || ""),
        "ssid": String(network.name || ""),
        "deviceName": String(device.name || ""),
        "address": String(device.address || ""),
        "type": "wifi",
        "strength": Math.round(Number(network.signalStrength || 0) * 100),
        "security": enums.wifiSecurity.toString(securityType),
        "securityType": securityType,
        "isSecure": securityType !== enums.wifiSecurity.Open && securityType !== enums.wifiSecurity.Owe,
        "known": !!network.known,
        "saved": !!network.known,
        "active": !!network.connected,
        "connected": !!network.connected,
        "state": enums.connectionState.toString(network.state),
        "stateChanging": !!network.stateChanging,
        "askingPassword": passwordMatches,
        "profiles": (network.nmSettings || []).map(settings => {
            return describeProfile(settings, network, device, "wifi", enums);
        }),
        "nativeNetwork": network
    };
}

function describeProfile(settings, network, device, type, enums) {
    const map = settings ? settings.read() : {};
    const connection = map.connection || {};
    const ipv4 = map.ipv4 || {};
    const dnsData = ipv4["dns-data"] || [];
    const legacyDns = ipv4.dns || [];
    const securityType = network ? network.security : undefined;
    return {
        "uuid": String(settings ? settings.uuid || "" : ""),
        "name": String(settings ? settings.id || network.name || "" : ""),
        "ssid": String(network ? network.name || "" : ""),
        "type": type,
        "deviceName": String(device ? device.name || "" : ""),
        "deviceAddress": String(device ? device.address || "" : ""),
        "networkConnected": !!(network && network.connected),
        "strength": network ? Math.round(Number(network.signalStrength || 0) * 100) : 0,
        "autoconnect": connection.autoconnect === undefined ? true : !!connection.autoconnect,
        "ipv4Method": String(ipv4.method || "auto"),
        "customDns": !!ipv4["ignore-auto-dns"] || dnsData.length > 0 || legacyDns.length > 0,
        "security": network ? enums.wifiSecurity.toString(securityType) : "",
        "isSecure": !!(network && securityType !== enums.wifiSecurity.Open && securityType !== enums.wifiSecurity.Owe),
        "nativeSettings": settings,
        "nativeNetwork": network
    };
}

function describeWiredNetwork(device, network, translate, enums) {
    return {
        "name": String(network.name || device.name || translate("Wired network")),
        "deviceName": String(device.name || ""),
        "address": String(device.address || ""),
        "type": "wired",
        "known": !!network.known,
        "active": !!network.connected,
        "connected": !!network.connected,
        "state": enums.connectionState.toString(network.state),
        "stateChanging": !!network.stateChanging,
        "hasLink": !!device.hasLink,
        "linkSpeed": Number(device.linkSpeed || 0)
    };
}

function resolveNativeNetwork(network, wiredDevices, wifiDevices) {
    if (!network)
        return null;

    const type = String(network.type || "wifi");
    const deviceName = String(network.deviceName || "");
    if (type === "wired") {
        const wiredDevice = wiredDevices.find(device => {
            return device && (deviceName.length === 0 || device.name === deviceName);
        });
        return wiredDevice ? wiredDevice.network : null;
    }
    const ssid = String(network.ssid || network.name || network);
    for (const device of wifiDevices) {
        if (!device || (deviceName.length > 0 && device.name !== deviceName))
            continue;

        const match = (device.networks ? device.networks.values : []).find(candidate => {
            return candidate && candidate.name === ssid;
        });
        if (match)
            return match;
    }
    return null;
}

function isPskSecurity(securityType, enums) {
    return securityType === enums.WpaPsk || securityType === enums.Wpa2Psk || securityType === enums.Sae;
}

function profileSnapshot(profile, uintToIpv4) {
    const settings = profile && profile.nativeSettings;
    if (!settings)
        return null;

    const map = settings.read();
    const ipv4 = map.ipv4 || {};
    const connection = map.connection || {};
    const addressData = ipv4["address-data"] || [];
    const legacyAddresses = ipv4.addresses || [];
    let address = "";
    if (addressData.length > 0) {
        const first = addressData[0];
        address = String(first.address || "") + "/" + String(first.prefix === undefined ? 24 : first.prefix);
    } else if (legacyAddresses.length > 0 && legacyAddresses[0].length >= 2) {
        address = uintToIpv4(Number(legacyAddresses[0][0])) + "/" + String(legacyAddresses[0][1]);
    }
    const dnsData = ipv4["dns-data"] || [];
    const dns = dnsData.length > 0 ? dnsData.map(value => {
        return String(value);
    }) : (ipv4.dns || []).map(value => {
        return uintToIpv4(Number(value));
    });
    const customDns = !!ipv4["ignore-auto-dns"];
    const method = String(ipv4.method || "auto");
    return {
        "method": method === "manual" ? "manual" : method === "auto" ? (customDns ? "auto-dns" : "auto") : method,
        "address": address,
        "gateway": String(ipv4.gateway || ""),
        "dns": dns.join(", "),
        "ignoreAutoDns": customDns,
        "autoconnect": connection.autoconnect === undefined ? true : !!connection.autoconnect
    };
}

function validIpv4(value) {
    const parts = String(value || "").split(".");
    return parts.length === 4 && parts.every(part => {
        return /^\d{1,3}$/.test(part) && Number(part) >= 0 && Number(part) <= 255;
    });
}

function normalizedDns(value) {
    return String(value || "").trim().split(/[\s,]+/).filter(item => {
        return item.length > 0;
    });
}

function utf8Length(value) {
    try {
        return encodeURIComponent(String(value || "")).replace(/%[0-9A-Fa-f]{2}|./g, "x").length;
    } catch (error) {
        return 33;
    }
}

function profileMatchesExpected(settings, expected, uintToIpv4, normalizedDnsFn) {
    const actual = profileSnapshot({
        "nativeSettings": settings
    }, uintToIpv4);
    return actual && actual.method === expected.method && actual.address === expected.address && actual.gateway === expected.gateway && normalizedDnsFn(actual.dns).join(",") === normalizedDnsFn(expected.dns).join(",") && actual.autoconnect === expected.autoconnect;
}
