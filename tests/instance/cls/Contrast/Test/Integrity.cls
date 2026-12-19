/// Checks of our own tables: each table's columns, keys and indexes as compiled, and the references between rows.
/// <p><method>TestColumns</method> reads the compiled class dictionary for every table listed in the XData block
/// <code>Tables</code> and compares it with the list: the SQL table, each column's type, length, null rule and
/// allowed values, the indexes, and the class parameters. It also offers a value outside each list of allowed values
/// and expects it refused.</p>
Class Contrast.Test.Integrity Extends %UnitTest.TestCase
{

/// The tables as they must compile. For each table: <code>key</code> (the columns of the unique index KeyIdx, in
/// order), <code>indexes</code> (every other index: its columns and whether it is unique), <code>dstime</code> (1 when
/// the class sets DSTIME to AUTO), and <code>columns</code>: for each column its type, its length (0 when the type has
/// none), whether it is required, and its allowed values (empty when any value is allowed).
XData Tables [ MimeType = application/json ]
{
{
  "Workspace": {
    "key": ["id"],
    "indexes": [[["kind", "state"], 0], [["visitorId"], 0]],
    "dstime": 0,
    "columns": {
      "id": ["%Library.String", 32, 1, ""],
      "kind": ["%Library.String", 10, 1, ",base,scenario,visitor"],
      "scenario": ["%Library.String", 10, 1, ",friday,monday"],
      "visitorId": ["%Library.String", 16, 0, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "revision": ["%Library.Integer", 0, 1, ""],
      "planRevision": ["%Library.Integer", 0, 1, ""],
      "currentPlanId": ["%Library.String", 32, 1, ""],
      "state": ["%Library.String", 8, 1, ",active,expired,purged"],
      "snapshotId": ["%Library.String", 32, 1, ""],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "shelfLifeDays": ["%Library.Integer", 0, 1, ""],
      "shelfLifeLastDay": ["%Library.String", 8, 0, ",counts,too_soon"],
      "priorityRule": ["%Library.String", 32, 1, ",committed_placed_id,requested_placed_id"],
      "overdueBasis": ["%Library.String", 16, 1, ",past_committed,past_eta"],
      "timeZone": ["%Library.String", 64, 1, ""],
      "aiPreference": ["%Library.String", 8, 1, ",live,rules"],
      "rulesHash": ["%Library.String", 64, 1, ""],
      "issuesRaised": ["%Library.Integer", 0, 1, ""],
      "analysesRun": ["%Library.Integer", 0, 1, ""],
      "resetTimes": ["%Library.String", 16000, 1, ""],
      "releasesTotal": ["%Library.Integer", 0, 1, ""],
      "decisionsTotal": ["%Library.Integer", 0, 1, ""],
      "resetsTotal": ["%Library.Integer", 0, 1, ""],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""],
      "generationStartedAt": ["%Library.TimeStamp", 0, 1, ""],
      "expiredAt": ["%Library.TimeStamp", 0, 0, ""],
      "purgedAt": ["%Library.TimeStamp", 0, 0, ""]
    }
  },
  "Visitor": {
    "key": ["visitorId"],
    "indexes": [[["tokenHash"], 1], [["state", "expiresAt"], 0], [["sourceHash", "createdAt"], 0], [["createdAt"], 0]],
    "dstime": 0,
    "columns": {
      "visitorId": ["%Library.String", 16, 1, ""],
      "tokenHash": ["%Library.String", 64, 1, ""],
      "state": ["%Library.String", 8, 1, ",active,expired,purged"],
      "sourceHash": ["%Library.String", 16, 0, ""],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""],
      "lastSeenAt": ["%Library.TimeStamp", 0, 1, ""],
      "expiresAt": ["%Library.TimeStamp", 0, 1, ""]
    }
  },
  "PlanRun": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "generation", "planRevision"], 1]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "planRevision": ["%Library.Integer", 0, 1, ""],
      "workspaceRevision": ["%Library.Integer", 0, 1, ""],
      "cause": ["%Library.String", 10, 1, ",create,reset,refresh,release,cancel,receipt,settings"],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "rulesHash": ["%Library.String", 64, 1, ""],
      "planDigest": ["%Library.String", 64, 1, ""],
      "inputsHash": ["%Library.String", 64, 1, ""],
      "engineVersion": ["%Library.String", 32, 1, ""],
      "correlationId": ["%Library.String", 64, 1, ""],
      "openOrders": ["%Library.Integer", 0, 1, ""],
      "readyOrders": ["%Library.Integer", 0, 1, ""],
      "shortOrders": ["%Library.Integer", 0, 1, ""],
      "noLastingStockOrders": ["%Library.Integer", 0, 1, ""],
      "releasedOrders": ["%Library.Integer", 0, 1, ""],
      "remainingBaskets": ["%Library.Integer", 0, 1, ""],
      "readyBaskets": ["%Library.Integer", 0, 1, ""],
      "summary": ["%Library.String", 16000, 1, ""],
      "durationMs": ["%Library.Integer", 0, 1, ""],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""],
      "runOut": ["%Library.String", 0, 0, ""],
      "nextLots": ["%Library.String", 0, 0, ""]
    }
  },
  "PlanLine": {
    "key": ["workspaceId", "planId", "orderId"],
    "indexes": [[["workspaceId", "planId", "position"], 1], [["workspaceId", "planId", "state", "dueGroup"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "planId": ["%Library.String", 32, 1, ""],
      "orderId": ["%Library.String", 36, 1, ""],
      "position": ["%Library.Integer", 0, 1, ""],
      "state": ["%Library.String", 16, 1, ",ready,short,no_lasting_stock,released"],
      "dueGroup": ["%Library.String", 12, 1, ",overdue,today,next_7_days,later"],
      "committedShipDate": ["%Library.Date", 0, 1, ""],
      "placedDate": ["%Library.Date", 0, 1, ""],
      "shipDateForPlanning": ["%Library.Date", 0, 1, ""],
      "boundaryDate": ["%Library.Date", 0, 1, ""],
      "customerId": ["%Library.String", 16, 1, ""],
      "remainingBaskets": ["%Library.Integer", 0, 1, ""],
      "remainingDemandBaskets": ["%Library.Integer", 0, 1, ""],
      "primaryBlockerPartId": ["%Library.String", 16, 0, ""],
      "picks": ["%Library.String", 16000, 1, ""],
      "blockers": ["%Library.String", 16000, 1, ""],
      "releaseId": ["%Library.String", 32, 0, ""]
    }
  },
  "ShortageEpisode": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "generation", "openSlot"], 1], [["workspaceId", "generation", "state"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 48, 1, ""],
      "partId": ["%Library.String", 16, 1, ""],
      "state": ["%Library.String", 20, 1, ",decision_required,action_outstanding,resolved"],
      "openSlot": ["%Library.String", 48, 1, ""],
      "evidenceRevision": ["%Library.Integer", 0, 1, ""],
      "decisionDigest": ["%Library.String", 64, 1, ""],
      "lastTrigger": ["%Library.String", 20, 0, ",receipt,next_day_review,evidence_changed"],
      "lastDecisionIssueId": ["%Library.String", 48, 0, ""],
      "lastOption": ["%Library.String", 16, 0, ",ask_dock,chase_supplier,hold_review"],
      "lastShipmentId": ["%Library.String", 36, 0, ""],
      "openedPlanId": ["%Library.String", 32, 1, ""],
      "resolvedPlanId": ["%Library.String", 32, 0, ""],
      "openedPlanningDate": ["%Library.Date", 0, 1, ""],
      "openedAt": ["%Library.TimeStamp", 0, 1, ""],
      "decidedAt": ["%Library.TimeStamp", 0, 0, ""],
      "resolvedAt": ["%Library.TimeStamp", 0, 0, ""]
    }
  },
  "ShortageState": {
    "key": ["workspaceId", "episodeId"],
    "indexes": [[["workspaceId", "generation", "partId"], 0], [["workspaceId", "isCurrent"], 0]],
    "dstime": 1,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "episodeId": ["%Library.String", 48, 1, ""],
      "partId": ["%Library.String", 16, 1, ""],
      "planId": ["%Library.String", 32, 1, ""],
      "planRevision": ["%Library.Integer", 0, 1, ""],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "state": ["%Library.String", 20, 1, ",decision_required,action_outstanding,resolved"],
      "decisionRequired": ["%Library.Boolean", 0, 1, ""],
      "ordersOverdue": ["%Library.Integer", 0, 1, ""],
      "ordersToday": ["%Library.Integer", 0, 1, ""],
      "ordersNext7Days": ["%Library.Integer", 0, 1, ""],
      "ordersLater": ["%Library.Integer", 0, 1, ""],
      "ordersBlocked": ["%Library.Integer", 0, 1, ""],
      "ordersOnlyBlocker": ["%Library.Integer", 0, 1, ""],
      "unitsShort": ["%Library.Integer", 0, 1, ""],
      "eligibleUnits": ["%Library.Integer", 0, 1, ""],
      "evidenceRevision": ["%Library.Integer", 0, 1, ""],
      "isCurrent": ["%Library.Boolean", 0, 1, ""],
      "updatedAt": ["%Library.TimeStamp", 0, 1, ""]
    }
  },
  "DecisionIssue": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "generation", "episodeId", "evidenceRevision", "subjectKind"], 1], [["productIssueUid"], 1], [["workspaceId", "generation", "state"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 64, 1, ""],
      "subjectKind": ["%Library.String", 10, 1, ",shortage,humidity"],
      "episodeId": ["%Library.String", 48, 1, ""],
      "evidenceRevision": ["%Library.Integer", 0, 1, ""],
      "route": ["%Library.String", 4, 1, ",kpi,api"],
      "simulated": ["%Library.Boolean", 0, 1, ""],
      "productIssueUid": ["%Library.String", 64, 0, ""],
      "state": ["%Library.String", 20, 1, ",raising,analysing,awaiting_decision,deciding,decided,superseded,cancelled,failed"],
      "decisionDigest": ["%Library.String", 64, 1, ""],
      "bundleHash": ["%Library.String", 64, 0, ""],
      "legalOptions": ["%Library.String", 8, 1, ""],
      "rulesPick": ["%Library.String", 16, 1, ",ask_dock,chase_supplier,hold_review,inspect,dismiss"],
      "rulesPickShipmentId": ["%Library.String", 36, 0, ""],
      "workflowTaskId": ["%Library.String", 16, 0, ""],
      "aiRecordId": ["%Library.String", 32, 0, ""],
      "analysisOperationId": ["%Library.String", 32, 0, ""],
      "selectedOption": ["%Library.String", 16, 0, ",ask_dock,chase_supplier,hold_review,inspect,dismiss"],
      "comment": ["%Library.String", 500, 0, ""],
      "decidedBy": ["%Library.String", 8, 0, ",local,visitor,product"],
      "choiceSource": ["%Library.String", 16, 0, ",panel,product_worklist"],
      "productStatus": ["%Library.String", 32, 0, ""],
      "productResolutionType": ["%Library.String", 32, 0, ""],
      "raisedAt": ["%Library.TimeStamp", 0, 1, ""],
      "linkedAt": ["%Library.TimeStamp", 0, 0, ""],
      "decidedAt": ["%Library.TimeStamp", 0, 0, ""],
      "closedAt": ["%Library.TimeStamp", 0, 0, ""],
      "inspectedAt": ["%Library.TimeStamp", 0, 0, ""],
      "correlationId": ["%Library.String", 64, 1, ""]
    }
  },
  "Preview": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "generation", "state"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 35, 1, ""],
      "state": ["%Library.String", 8, 1, ",valid,used,expired"],
      "selection": ["%Library.String", 16, 0, ",due_now"],
      "orderIds": ["%Library.String", 16000, 1, ""],
      "excluded": ["%Stream.GlobalCharacter", 0, 1, ""],
      "picks": ["%Stream.GlobalCharacter", 0, 1, ""],
      "releaseDigest": ["%Library.String", 64, 1, ""],
      "rulesHash": ["%Library.String", 64, 1, ""],
      "planId": ["%Library.String", 32, 1, ""],
      "workspaceRevision": ["%Library.Integer", 0, 1, ""],
      "orderCount": ["%Library.Integer", 0, 1, ""],
      "basketCount": ["%Library.Integer", 0, 1, ""],
      "unitCount": ["%Library.Integer", 0, 1, ""],
      "lotCount": ["%Library.Integer", 0, 1, ""],
      "usedByReleaseId": ["%Library.String", 32, 0, ""],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""],
      "expiresAt": ["%Library.TimeStamp", 0, 1, ""]
    }
  },
  "Release": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "generation", "state"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "state": ["%Library.String", 10, 1, ",released,cancelled"],
      "previewId": ["%Library.String", 35, 1, ""],
      "orderIds": ["%Library.String", 16000, 1, ""],
      "orderCount": ["%Library.Integer", 0, 1, ""],
      "basketCount": ["%Library.Integer", 0, 1, ""],
      "unitCount": ["%Library.Integer", 0, 1, ""],
      "lotCount": ["%Library.Integer", 0, 1, ""],
      "releaseDigest": ["%Library.String", 64, 1, ""],
      "rulesHash": ["%Library.String", 64, 1, ""],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "planIdBefore": ["%Library.String", 32, 1, ""],
      "planIdAfter": ["%Library.String", 32, 1, ""],
      "approvedBy": ["%Library.String", 8, 1, ",local,visitor"],
      "idempotencyKey": ["%Library.String", 36, 1, ""],
      "approvedAt": ["%Library.TimeStamp", 0, 1, ""],
      "cancelledAt": ["%Library.TimeStamp", 0, 0, ""],
      "cancelledBy": ["%Library.String", 8, 0, ",local,visitor,system,product"],
      "correlationId": ["%Library.String", 64, 1, ""]
    }
  },
  "Reservation": {
    "key": ["workspaceId", "releaseId", "orderId", "lotId"],
    "indexes": [[["workspaceId", "generation", "lotId", "state"], 0], [["workspaceId", "releaseId"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "releaseId": ["%Library.String", 32, 1, ""],
      "orderId": ["%Library.String", 36, 1, ""],
      "lotId": ["%Library.String", 48, 1, ""],
      "partId": ["%Library.String", 16, 1, ""],
      "quantity": ["%Library.Integer", 0, 1, ""],
      "state": ["%Library.String", 8, 1, ",active,released"],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""],
      "releasedAt": ["%Library.TimeStamp", 0, 0, ""]
    }
  },
  "PackingTask": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "releaseId"], 1], [["workflowTaskId"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "releaseId": ["%Library.String", 32, 1, ""],
      "state": ["%Library.String", 10, 1, ",pending,open,started,cancelled"],
      "subject": ["%Library.String", 200, 1, ""],
      "manifest": ["%Stream.GlobalCharacter", 0, 1, ""],
      "workflowTaskId": ["%Library.String", 16, 0, ""],
      "openedAt": ["%Library.TimeStamp", 0, 0, ""],
      "startedAt": ["%Library.TimeStamp", 0, 0, ""],
      "cancelledAt": ["%Library.TimeStamp", 0, 0, ""]
    }
  },
  "Handoff": {
    "key": ["workspaceId", "id"],
    "indexes": [[["state", "nextAttemptAt"], 0], [["workspaceId", "kind", "objectId", "state"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "kind": ["%Library.String", 24, 1, ",packing_task_create,packing_task_start,packing_task_cancel,reservation_mirror,decision_flag_sync,decision_issue_raise,decision_complete,decision_task_cancel,humidity_flag_sync,humidity_issue_raise,receipt_mirror"],
      "state": ["%Library.String", 10, 1, ",queued,running,delivered,failed,cancelled"],
      "targetGeneration": ["%Library.Integer", 0, 1, ""],
      "objectType": ["%Library.String", 24, 1, ",workspace,plan,release,packing_task,shortage,decision_issue,receipt,handoff,exposure_episode,product_part,product_lot,product_location,product_issue"],
      "objectId": ["%Library.String", 64, 1, ""],
      "payload": ["%Library.String", 16000, 1, ""],
      "attempts": ["%Library.Integer", 0, 1, ""],
      "nextAttemptAt": ["%Library.TimeStamp", 0, 1, ""],
      "claimedAt": ["%Library.TimeStamp", 0, 0, ""],
      "deliveredAt": ["%Library.TimeStamp", 0, 0, ""],
      "firstAttemptAt": ["%Library.TimeStamp", 0, 0, ""],
      "productRef": ["%Library.String", 64, 0, ""],
      "lastError": ["%Library.String", 500, 0, ""],
      "replacedById": ["%Library.String", 32, 0, ""],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""],
      "correlationId": ["%Library.String", 64, 1, ""],
      "firstNotYetAt": ["%Library.TimeStamp", 0, 0, ""]
    }
  },
  "Receipt": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "generation", "shipmentId"], 1]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "kind": ["%Library.String", 10, 1, ",dock,simulated"],
      "shipmentId": ["%Library.String", 36, 1, ""],
      "receivedDate": ["%Library.Date", 0, 1, ""],
      "label": ["%Library.String", 40, 0, ""],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "recordedAt": ["%Library.TimeStamp", 0, 1, ""]
    }
  },
  "ReceiptLine": {
    "key": ["workspaceId", "receiptId", "partId"],
    "indexes": [],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "receiptId": ["%Library.String", 32, 1, ""],
      "partId": ["%Library.String", 16, 1, ""],
      "shipmentLineId": ["%Library.String", 40, 1, ""],
      "lotId": ["%Library.String", 48, 1, ""],
      "quantity": ["%Library.Integer", 0, 1, ""],
      "expiryDate": ["%Library.Date", 0, 1, ""]
    }
  },
  "WeatherObservation": {
    "key": ["source", "observedAt"],
    "indexes": [],
    "dstime": 0,
    "columns": {
      "source": ["%Library.String", 8, 1, ",live,fixture"],
      "observedAt": ["%Library.TimeStamp", 0, 1, ""],
      "locationId": ["%Library.String", 16, 1, ""],
      "relativeHumidityPct": ["%Library.Integer", 0, 1, ""],
      "fetchedAt": ["%Library.TimeStamp", 0, 1, ""]
    }
  },
  "ExposureEpisode": {
    "key": ["id"],
    "indexes": [[["source", "firstHourAt"], 0], [["isNewest"], 0]],
    "dstime": 1,
    "columns": {
      "id": ["%Library.String", 32, 1, ""],
      "source": ["%Library.String", 8, 1, ",live,fixture"],
      "state": ["%Library.String", 8, 1, ",active,ended"],
      "firstHourAt": ["%Library.TimeStamp", 0, 1, ""],
      "lastHourAt": ["%Library.TimeStamp", 0, 1, ""],
      "hours": ["%Library.Integer", 0, 1, ""],
      "peakPct": ["%Library.Integer", 0, 1, ""],
      "thresholdPct": ["%Library.Integer", 0, 1, ""],
      "minHours": ["%Library.Integer", 0, 1, ""],
      "isNewest": ["%Library.Boolean", 0, 1, ""],
      "openedAt": ["%Library.TimeStamp", 0, 1, ""],
      "endedAt": ["%Library.TimeStamp", 0, 0, ""]
    }
  },
  "AiRecord": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "episodeId", "evidenceRevision"], 1], [["startedAt"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "decisionIssueId": ["%Library.String", 64, 1, ""],
      "episodeId": ["%Library.String", 48, 1, ""],
      "evidenceRevision": ["%Library.Integer", 0, 1, ""],
      "mode": ["%Library.String", 5, 1, ",rules,live"],
      "source": ["%Library.String", 5, 1, ",model,rules"],
      "fallbackReason": ["%Library.String", 16, 0, ",no_key,switched_off,budget_spent,timeout,provider_error,output_refused,model_not_priced"],
      "provider": ["%Library.String", 64, 0, ""],
      "model": ["%Library.String", 64, 0, ""],
      "promptVersion": ["%Library.String", 64, 0, ""],
      "bundleHash": ["%Library.String", 64, 1, ""],
      "bundle": ["%Stream.GlobalCharacter", 0, 1, ""],
      "outputRaw": ["%Stream.GlobalCharacter", 0, 0, ""],
      "output": ["%Library.String", 16000, 1, ""],
      "validation": ["%Library.String", 16000, 1, ""],
      "inputTokens": ["%Library.Integer", 0, 0, ""],
      "outputTokens": ["%Library.Integer", 0, 0, ""],
      "costMicroUsd": ["%Library.Integer", 0, 0, ""],
      "durationMs": ["%Library.Integer", 0, 0, ""],
      "startedAt": ["%Library.TimeStamp", 0, 1, ""],
      "endedAt": ["%Library.TimeStamp", 0, 0, ""],
      "correlationId": ["%Library.String", 64, 1, ""]
    }
  },
  "AuditEvent": {
    "key": ["workspaceId", "id"],
    "indexes": [[["workspaceId", "generation", "seq"], 1], [["workspaceId", "type", "at"], 0]],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "seq": ["%Library.Integer", 0, 1, ""],
      "type": ["%Library.String", 24, 1, ",import_completed,workspace_created,workspace_reset,workspace_expired,settings_changed,plan_published,release_approved,release_cancelled,packing_started,handoff_delivered,handoff_failed,shortage_opened,shortage_resolved,decision_issue_raised,analysis_completed,decision_recorded,decision_superseded,receipt_recorded,exposure_opened,exposure_ended,ai_called,ai_fallback,late_work_refused,inspection_answered"],
      "at": ["%Library.TimeStamp", 0, 1, ""],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "workspaceRevision": ["%Library.Integer", 0, 1, ""],
      "actor": ["%Library.String", 8, 1, ",local,visitor,system,product"],
      "objectType": ["%Library.String", 24, 0, ",workspace,plan,release,packing_task,shortage,decision_issue,receipt,handoff,exposure_episode,product_part,product_lot,product_location,product_issue"],
      "objectId": ["%Library.String", 64, 0, ""],
      "detail": ["%Library.String", 16000, 1, ""],
      "correlationId": ["%Library.String", 64, 1, ""]
    }
  },
  "RequestKey": {
    "key": ["workspaceId", "generation", "key"],
    "indexes": [],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "requestGeneration": ["%Library.Integer", 0, 0, ""],
      "key": ["%Library.String", 36, 1, ""],
      "requestHash": ["%Library.String", 64, 1, ""],
      "method": ["%Library.String", 8, 1, ""],
      "path": ["%Library.String", 200, 1, ""],
      "httpStatus": ["%Library.Integer", 0, 1, ""],
      "responseBody": ["%Stream.GlobalCharacter", 0, 1, ""],
      "truncated": ["%Library.Boolean", 0, 1, ""],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""]
    }
  },
  "Operation": {
    "key": ["workspaceId", "id"],
    "indexes": [],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "id": ["%Library.String", 32, 1, ""],
      "kind": ["%Library.String", 16, 1, ",plan_refresh,analysis,decision,handoff,reset"],
      "state": ["%Library.String", 10, 1, ",pending,running,succeeded,failed"],
      "objectType": ["%Library.String", 24, 1, ",shortage,decision_issue,release,packing_task,workspace"],
      "objectId": ["%Library.String", 64, 1, ""],
      "result": ["%Library.String", 16000, 0, ""],
      "errorCode": ["%Library.String", 32, 0, ",bad_request,idempotency_key_required,visitor_required,csrf,read_only,not_found,method_not_allowed,idempotency_conflict,stale_preview,preview_expired,already_released,stale_evidence,already_decided,option_not_legal,cancel_refused,invalid_state,generation_ended,plan_changed,workspace_expired,too_large,data_error,rate_limited,quota_exceeded,server_error,product_call_failed,workspace_busy,not_ready,production_stopped"],
      "createdAt": ["%Library.TimeStamp", 0, 1, ""],
      "startedAt": ["%Library.TimeStamp", 0, 0, ""],
      "endedAt": ["%Library.TimeStamp", 0, 0, ""],
      "correlationId": ["%Library.String", 64, 1, ""]
    }
  },
  "InstallStage": {
    "key": ["stage"],
    "indexes": [],
    "dstime": 0,
    "columns": {
      "stage": ["%Library.String", 12, 1, ",instance,ipm,code,data,workspace,product_loop"],
      "state": ["%Library.String", 8, 1, ",pending,running,done,failed"],
      "attempt": ["%Library.Integer", 0, 1, ""],
      "moduleVersion": ["%Library.String", 40, 1, ""],
      "productVersion": ["%Library.String", 40, 1, ""],
      "detail": ["%Stream.GlobalCharacter", 0, 0, ""],
      "startedAt": ["%Library.TimeStamp", 0, 0, ""],
      "endedAt": ["%Library.TimeStamp", 0, 0, ""]
    }
  },
  "LotEligibility": {
    "key": ["workspaceId", "lotId"],
    "indexes": [],
    "dstime": 1,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "lotId": ["%Library.String", 48, 1, ""],
      "partId": ["%Library.String", 16, 1, ""],
      "planId": ["%Library.String", 32, 1, ""],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "windowDate": ["%Library.Date", 0, 1, ""],
      "expiry": ["%Library.String", 19, 0, ""],
      "band": ["%Library.String", 14, 1, ",expired,inside_window,eligible,no_expiry"],
      "quantity": ["%Library.Integer", 0, 1, ""],
      "freeQuantity": ["%Library.Integer", 0, 1, ""]
    }
  },
  "BoardFigure": {
    "key": ["workspaceId", "figureId"],
    "indexes": [],
    "dstime": 0,
    "columns": {
      "workspaceId": ["%Library.String", 32, 1, ""],
      "generation": ["%Library.Integer", 0, 1, ""],
      "figureId": ["%Library.String", 24, 1, ",supplier_on_time,stock_inside_window,orders_past_committed,humidity"],
      "formulaId": ["%Library.String", 40, 1, ",supplier_on_time_v1,stock_inside_window_v1,orders_past_committed_v1,humidity_v1"],
      "planId": ["%Library.String", 32, 1, ""],
      "planningDate": ["%Library.Date", 0, 1, ""],
      "numerator": ["%Library.Integer", 0, 0, ""],
      "denominator": ["%Library.Integer", 0, 0, ""],
      "secondNumerator": ["%Library.Integer", 0, 0, ""],
      "bySupplier": ["%Library.String", 64000, 0, ""],
      "value": ["%Library.Integer", 0, 0, ""],
      "source": ["%Library.String", 8, 0, ",live,fixture,off"],
      "freshness": ["%Library.String", 8, 0, ",fresh,stale,replay,none"],
      "calculatedAt": ["%Library.TimeStamp", 0, 1, ""],
      "lotCount": ["%Library.Integer", 0, 0, ""],
      "lotsExpireBy": ["%Library.Date", 0, 0, ""]
    }
  }
}
}

/// The list of XData Tables.
ClassMethod Tables() As %DynamicObject
{
	Set xdata = ##class(%Dictionary.CompiledXData).%OpenId($classname()_"||Tables")
	Do xdata.Data.Rewind()
	Quit ##class(%DynamicObject).%FromJSON(xdata.Data)
}

/// Every listed table compiles exactly as listed.
Method TestColumns()
{
	Set tables = ..Tables(), it = tables.%GetIterator()
	While it.%GetNext(.name, .spec) {
		Do ..CheckTable(name, spec)
	}
}

/// The checks of one table.
Method CheckTable(name As %String, spec As %DynamicObject)
{
	Set cls = "Contrast.Data."_name
	Set compiled = ##class(%Dictionary.CompiledClass).%OpenId(cls)
	If '$$$AssertTrue($isobject(compiled), cls_" is compiled") Quit
	Do $$$AssertEquals(compiled.ClassType, "persistent", cls_" is persistent")
	Do $$$AssertEquals(compiled.SqlSchemaName_"."_compiled.SqlTableName, "Contrast_Data."_name, cls_" is table Contrast_Data."_name)

	// The columns: exactly the listed ones, each as listed.
	Set columns = spec.columns, seen = 0
	Set key = "" For {
		Set key = $order(^oddCOM(cls, "a", key)) Quit:key=""
		Continue:$extract(key)="%"
		Set seen = seen + 1
		Set want = columns.%Get(key)
		If '$$$AssertTrue($isobject(want), cls_" has no column "_key_" beyond the listed ones") Continue
		Set prop = ##class(%Dictionary.CompiledProperty).%OpenId(cls_"||"_key)
		Do $$$AssertEquals(prop.Type, want.%Get(0), cls_"."_key_" type")
		Do $$$AssertEquals(+prop.Parameters.GetAt("MAXLEN"), want.%Get(1), cls_"."_key_" length")
		Do $$$AssertEquals(+prop.Required, want.%Get(2), cls_"."_key_" required")
		Do $$$AssertEquals(prop.Parameters.GetAt("VALUELIST"), want.%Get(3), cls_"."_key_" allowed values")
		Do $$$AssertEquals(prop.SqlFieldName, key, cls_"."_key_" SQL name")
		If want.%Get(3) '= "" {
			Set sc = $classmethod(cls, key_"IsValid", "not-a-listed-value")
			Do $$$AssertStatusNotOK(sc, cls_"."_key_" refuses a value outside its list")
			Set sc = $classmethod(cls, key_"IsValid", $piece(want.%Get(3), ",", 2))
			Do $$$AssertStatusOK(sc, cls_"."_key_" takes its first listed value")
		}
	}
	Set count = 0, it = columns.%GetIterator() While it.%GetNext(.k) { Set count = count + 1 }
	Do $$$AssertEquals(seen, count, cls_" has the "_count_" listed columns")

	// The indexes: KeyIdx unique on the key, and exactly the listed others.
	Set keyIdx = ##class(%Dictionary.CompiledIndex).%OpenId(cls_"||KeyIdx")
	If $$$AssertTrue($isobject(keyIdx), cls_" has KeyIdx") {
		Do $$$AssertTrue(keyIdx.Unique, cls_".KeyIdx is unique")
		Do $$$AssertEquals(..Columns(keyIdx.Properties), ..Join(spec.key), cls_".KeyIdx columns")
	}
	Set want = "", it = spec.indexes.%GetIterator()
	While it.%GetNext(, .idx) { Set want(..Join(idx.%Get(0))_" unique="_+idx.%Get(1)) = "" }
	Set def = ##class(%Dictionary.ClassDefinition).%OpenId(cls)
	For i = 1:1:def.Indices.Count() {
		Set idx = def.Indices.GetAt(i)
		Continue:idx.Name="KeyIdx"
		Set line = ..Columns(idx.Properties)_" unique="_+idx.Unique
		Do $$$AssertTrue($data(want(line)), cls_" index "_idx.Name_" ("_line_") is listed")
		Kill want(line)
	}
	Set line = "" For { Set line = $order(want(line)) Quit:line=""  Do $$$AssertFailure(cls_" lacks the index "_line) }

	// No behaviour and no other class parameter: no method, trigger, foreign key or callback of its own.
	Do $$$AssertEquals(def.Methods.Count(), 0, cls_" defines no method")
	Do $$$AssertEquals(def.Triggers.Count(), 0, cls_" defines no trigger")
	Do $$$AssertEquals(def.ForeignKeys.Count(), 0, cls_" defines no foreign key")
	Set params = "" For i = 1:1:def.Parameters.Count() { Set params = params_$listbuild(def.Parameters.GetAt(i).Name) }
	Do $$$AssertEquals($listtostring(params), $select(spec.dstime: "DSTIME", 1: ""), cls_" class parameters")
	If spec.dstime Do $$$AssertEquals($parameter(cls, "DSTIME"), "AUTO", cls_" DSTIME is AUTO")
}

/// The columns of an index definition's Properties text, comma separated.
ClassMethod Columns(properties As %String) As %String
{
	Set out = ""
	For i = 1:1:$length(properties, ",") { Set out = out_$listbuild($zstrip($piece($piece(properties, ",", i), ":", 1), "<>W")) }
	Quit $listtostring(out)
}

/// A JSON array of names, comma separated.
ClassMethod Join(names As %DynamicArray) As %String
{
	Set out = "", it = names.%GetIterator()
	While it.%GetNext(, .n) { Set out = out_$listbuild(n) }
	Quit $listtostring(out)
}

/// The references between rows, each resolved by one query that counts the rows whose reference does not resolve.
/// A reference to our own rows is by workspace and id; a reference to a product record is by the product's uid.
/// Each query is a key, its text the query.
XData References [ MimeType = application/json ]
{
{
  "PlanLine.orderId": "SELECT COUNT(*) FROM Contrast_Data.PlanLine l WHERE NOT EXISTS (SELECT 1 FROM SC_Data.SalesOrder s WHERE s.uid = l.orderId)",
  "PlanLine.planId": "SELECT COUNT(*) FROM Contrast_Data.PlanLine l WHERE NOT EXISTS (SELECT 1 FROM Contrast_Data.PlanRun p WHERE p.workspaceId = l.workspaceId AND p.id = l.planId)",
  "PlanLine.releaseId": "SELECT COUNT(*) FROM Contrast_Data.PlanLine l WHERE l.releaseId IS NOT NULL AND NOT EXISTS (SELECT 1 FROM Contrast_Data.Release r WHERE r.workspaceId = l.workspaceId AND r.id = l.releaseId)",
  "DecisionIssue.episodeId": "SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d WHERE (d.subjectKind = 'shortage' AND NOT EXISTS (SELECT 1 FROM Contrast_Data.ShortageEpisode e WHERE e.workspaceId = d.workspaceId AND e.id = d.episodeId)) OR (d.subjectKind = 'humidity' AND NOT EXISTS (SELECT 1 FROM Contrast_Data.ExposureEpisode x WHERE x.id = d.episodeId))",
  "DecisionIssue.productIssueUid": "SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d WHERE d.productIssueUid IS NOT NULL AND d.simulated = 0 AND d.state IN ('analysing', 'awaiting_decision', 'deciding') AND NOT EXISTS (SELECT 1 FROM SC_Data.Issue i WHERE i.uid = d.productIssueUid)",
  "Reservation.lotId": "SELECT COUNT(*) FROM Contrast_Data.Reservation r WHERE NOT EXISTS (SELECT 1 FROM SC_Data.ProductInventory i WHERE i.uid = r.lotId) AND NOT EXISTS (SELECT 1 FROM Contrast_Data.ReceiptLine c WHERE c.workspaceId = r.workspaceId AND c.lotId = r.lotId)",
  "Reservation.orderId": "SELECT COUNT(*) FROM Contrast_Data.Reservation r WHERE NOT EXISTS (SELECT 1 FROM SC_Data.SalesOrder s WHERE s.uid = r.orderId)"
}
}

/// Every reference between rows resolves. A product issue uid is checked only while the issue is open in our rows
/// (analysing, awaiting a decision, or deciding): before that the product may not have created it yet, and after it
/// the product may have removed a closed issue. It reads only.
Method TestReferences()
{
	Set xdata = ##class(%Dictionary.CompiledXData).%OpenId($classname()_"||References")
	Do xdata.Data.Rewind()
	Set queries = ##class(%DynamicObject).%FromJSON(xdata.Data), it = queries.%GetIterator()
	While it.%GetNext(.name, .sql) {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
		If '$$$AssertEquals(rs.%SQLCODE, 0, name_": the query runs") Continue
		Do rs.%Next()
		Do $$$AssertEquals(rs.%GetData(1), 0, name_": every reference resolves")
	}
}

}
