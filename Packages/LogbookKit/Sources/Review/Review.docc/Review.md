# ``Review``

Review decisions about findings, carried from one audit run to the next.

## Overview

A ``ReviewRecord`` holds a ``ReviewDecision`` about one finding and, for a correction, the option chosen. ``DecisionCarryForward`` keeps a decision for the next ``ReviewedAudit`` only while its records and facts are unchanged.

## Topics

### Decisions

- ``ReviewDecision``
- ``ReviewRecord``

### Runs

- ``ReviewedAudit``
- ``AuditIdentity``
- ``DecisionCarryForward``
- ``CarryForwardResult``
- ``ReviewedFinding``
- ``RetiredFinding``
