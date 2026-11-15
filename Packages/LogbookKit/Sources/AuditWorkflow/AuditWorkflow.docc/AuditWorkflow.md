# ``AuditWorkflow``

Runs, reviews and applies a whole Audit & Fix pass.

## Overview

``AuditRunner`` composes every audit over a snapshot from ``AuditInputs`` and returns an ``AuditRun`` whose findings fall into ``ReviewQueue``s, narrowed to recent flights by an ``AuditScope``. ``EvidenceLibrary`` keeps the FlySto evidence and sync cursor in the logbook's workspace. ``ReviewBook`` holds the user's decisions, saved as ``ReviewState`` and carried forward between runs, and ``CSVExport`` writes the review as a spreadsheet. ``ApplyPlan`` plans approved fixes against a fresh snapshot, ``ApplyRunner`` applies and reverts its batches in order, and ``BatchDelivery`` delivers, journals and verifies each one, saving its journal entry before verification starts. ``SavedJournal`` keeps a journal that couldn't be read apart from one never saved, so nothing is recorded over it.

## Topics

### Running

- ``AuditRunner``
- ``AuditInputs``
- ``AuditRun``
- ``AuditNote``
- ``ReviewQueue``
- ``AuditScope``
- ``AircraftCoverage``

### Evidence

- ``EvidenceLibrary``
- ``FlyStoSyncState``
- ``FlyStoSyncSummary``
- ``StaleDataSources``

### Reviewing

- ``ReviewBook``
- ``ReviewState``
- ``CSVExport``

### Applying

- ``ApplyPlan``
- ``ApplyRunner``
- ``BatchEvent``
- ``BatchDelivery``
- ``ApplyError``
- ``JournalDocument``
- ``SavedJournal``
- ``JournalUnreadableError``
- ``BlockedChange``
- ``RevertError``
