---
id: TASK-16
title: 'Lexicon data: Ukrainian sources and trial merge'
status: In Progress
assignee: []
created_date: '2027-01-01T22:33:29Z'
updated_date: '2027-01-02T09:19:27Z'
field_updated_at:
  content: '2027-01-02T09:19:27.143Z'
  status: '2027-01-02T09:19:27.143Z'
labels: []
dependencies:
  - TASK-15
priority: high
ordinal: 16000
workflow_history:
  - at: '2027-01-01T22:33:29Z'
    status: To Do
  - at: '2027-01-02T09:19:27Z'
    from: To Do
    status: In Progress
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
openspec openspec/changes/lexicon-master-db tasks 1.2-1.7. Level L1. One pipeline per source; the contract and grammar profile are frozen after VESUM.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Each source has DATA.md, parser, accounting of records and items, and a clean sample
- [ ] #2 Trial merge of about 500 difficult words is read by hand
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2027-01-02 uk-vesum (1.2) checked against UD IU train and dev, and contract version 1 with the Ukrainian profile frozen (1.3, packages/lexicon-data/sources/uk-profile.md). Next: 1.4 to 1.6, then the trial merge 1.7.
<!-- SECTION:NOTES:END -->
