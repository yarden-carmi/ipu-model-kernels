{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar_base }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar_base }} ;;
    {% for i in range(6) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.{{ 'ADD.FIRST' if i == 0 else 'ADD' }} ;;
    {% endfor %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE reciprocal {{ full }} {{ qi }} {{ cr.scalar_base }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar_base }} LR0 ;;
    BNE {{ cr.pack }} CR1 packed_setup ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense_setup ;;
group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 tail ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.chunks }} chunk ;;
tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.groups }} group ;;
    HALT ;;
dense_setup:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ {{ cr.last_row }} CR0 dense_single ;;
    DEC LR1 1 ;;
dense_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} dense_loop ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
dense_single:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
packed_setup:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
packed_plane:
    SET LR3 CR0 ;;
packed_group:
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
packed_row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 CR0 ; SET LR7 CR0 ; SET LR5 CR0 ;;
packed_lane:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ;;
    ADDBI LRD6 1 ; ADDBI LRD8 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.last_row }} packed_lane ;;
    INC LR1 1 ; INC LR3 1 ; INC LR4 1 ;;
    BEQ LR3 {{ cr.height }} packed_store ;;
    BLT.S LR4 {{ cr.pack }} packed_row ;;
packed_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR3 {{ cr.height }} packed_group ;;
    BLT.S LR1 {{ cr.groups }} packed_plane ;;
    HALT ;;
