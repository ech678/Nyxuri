.pragma library

function popupTimeoutMs(expireTimeout, defaultPopupTimeoutMs) {
    if (expireTimeout <= 0)
        return defaultPopupTimeoutMs;
    return Math.max(1, Math.round(expireTimeout));
}

function durableHistorySource(source) {
    const value = source || "";
    return value.startsWith("image://qsimage/") ? "" : value;
}

function notifToJSON(notif) {
    return {
        "notificationId": notif.notificationId,
        "localKind": notif.localKind,
        "filePath": notif.filePath,
        "appIcon": durableHistorySource(notif.appIcon),
        "appName": notif.appName,
        "body": String(notif.body === undefined || notif.body === null ? "" : notif.body).slice(0, 65536),
        "desktopEntry": notif.desktopEntry,
        "image": durableHistorySource(notif.image),
        "receivedAt": notif.receivedAt,
        "summary": String(notif.summary === undefined || notif.summary === null ? "" : notif.summary).slice(0, 65536),
        "urgency": notif.urgency
    };
}

function stringifyList(notifications) {
    return JSON.stringify(notifications.filter(notif => !notif.isTransient).map(notif => notifToJSON(notif)), null, 2);
}

function appNameListForGroups(groups) {
    return Object.keys(groups).sort((a, b) => groups[b].receivedAt - groups[a].receivedAt);
}

function groupsForList(notifications, latestTimeForApp, systemLabel) {
    const groups = {};
    notifications.forEach(notif => {
        const appName = notif.appName || systemLabel;
        if (!groups[appName]) {
            groups[appName] = {
                appName,
                appIcon: notif.appIcon,
                notifications: [],
                receivedAt: 0
            };
        }
        groups[appName].notifications.push(notif);
        groups[appName].receivedAt = latestTimeForApp[appName] || notif.receivedAt;
        if (!groups[appName].appIcon && notif.appIcon)
            groups[appName].appIcon = notif.appIcon;
    });
    return groups;
}

function buildDerivedIndexes(list, systemLabel) {
    const nextLatest = {};
    const nextNotificationIndex = {};
    const nextPopupList = [];
    const nextGroups = {};
    const nextPopupGroups = {};
    const appendGroup = (groups, notif) => {
        const appName = notif.appName || systemLabel;
        if (!groups[appName]) {
            groups[appName] = {
                appName,
                appIcon: notif.appIcon,
                notifications: [],
                receivedAt: notif.receivedAt
            };
        }
        groups[appName].notifications.push(notif);
        groups[appName].receivedAt = notif.receivedAt;
        if (!groups[appName].appIcon && notif.appIcon)
            groups[appName].appIcon = notif.appIcon;
    };

    list.forEach(notif => {
        nextNotificationIndex[String(notif.notificationId)] = notif;
        if (!nextLatest[notif.appName] || notif.receivedAt > nextLatest[notif.appName])
            nextLatest[notif.appName] = notif.receivedAt;
        appendGroup(nextGroups, notif);
        if (notif.popup) {
            nextPopupList.push(notif);
            appendGroup(nextPopupGroups, notif);
        }
    });
    Object.keys(nextGroups).forEach(appName => {
        nextGroups[appName].receivedAt = nextLatest[appName] || nextGroups[appName].receivedAt;
    });
    Object.keys(nextPopupGroups).forEach(appName => {
        nextPopupGroups[appName].receivedAt = nextLatest[appName] || nextPopupGroups[appName].receivedAt;
        nextPopupGroups[appName].notifications.sort((a, b) => b.receivedAt - a.receivedAt);
    });
    nextPopupList.sort((a, b) => b.receivedAt - a.receivedAt);

    return {
        notificationIndex: nextNotificationIndex,
        latestTimeForApp: nextLatest,
        popupList: nextPopupList,
        groupsByAppName: nextGroups,
        popupGroupsByAppName: nextPopupGroups,
        appNameList: appNameListForGroups(nextGroups),
        popupAppNameList: appNameListForGroups(nextPopupGroups)
    };
}
