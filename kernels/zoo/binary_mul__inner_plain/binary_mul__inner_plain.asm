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
    {% for i in range(8 if in0_d3 == 197 else 6) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.{{ 'ADD.FIRST' if i == 0 else 'ADD' }} ;;
    {% endfor %}
    DEC LR0 1 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ; INC LR0 1 ;;
    {% endfor %}
    SET LR0 CR0 ;;
    ACTIVATE.QUANTIZE reciprocal {{ full }} {{ qi }} {{ cr.scalar_base }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar_base }} LR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
plane:
    SET LR4 CR0 ;;
pair:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
slot:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
element:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD10 7 ; INC LR5 1 ; INC LR6 1 ; INC LR7 1 ;;
    ADDBI LRD12 1 ; ADDBI LRD10 1 ;;
    SET LR9 LR7 ;;
    INC.MODP2 LR9 CR0 7 ;;
    BNE LR9 CR0 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
not_full:
    BGE.S LR5 {{ cr.width }} row_end ;;
    SET LR9 LR6 ;;
    INC.MODP2 LR9 CR0 7 ;;
    BNE LR9 CR0 element ;;
    SET LR6 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ; B element ;;
row_end:
    INC LR4 1 ; INC LR8 1 ;;
    BGE.S LR4 {{ cr.height }} odd_end ;;
    BLT.S LR8 CR1 slot ;;
    BEQ LR8 CR1 slot ;;
    BEQ LR7 CR0 pair ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pair_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B pair ;;
odd_end:
    BEQ LR7 CR0 odd_padding_check ;;
    BEQ LR8 CR1 odd_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pair_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; B plane_end ;;
odd_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pair_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
odd_padding_check:
    BNE LR8 CR1 plane_end ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR9 CR0 ;;
odd_padding:
    BEQ LR9 {{ cr.gap }} plane_end ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR9 1 ; B odd_padding ;;
plane_end:
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;
