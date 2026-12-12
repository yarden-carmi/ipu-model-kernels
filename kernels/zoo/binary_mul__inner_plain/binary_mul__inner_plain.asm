{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro scatter(advance=false, prefetch=false) %}
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7
    {% if advance %}; ADDBI LRD12 1{% endif %}
    {% if prefetch %}; ADD LR4 LR4 LR5 ; LD.MULT R0 LR4 {{ cr.in0 }}{% endif %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}
    SET LR14 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ;;
    BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense ;;
plane:
    SET LR2 CR0 ;;
row:
    SET LR7 CR0 ;;
tile:
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR7 1 ;;
    BNE {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H partial_product ;;
    MULT.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; BEQ LR7 {{ cr.oc }} tail_store ;;
    B normal_store ;;
partial_product:
    MULT.VE LR14 {{ cr.fp_top }} 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR14 {{ cr.fp_base }} 0 LR14 {{ full }} {{ qi }} ; ACC.SUB ; BEQ LR7 {{ cr.oc }} tail_store ;;
normal_store:
    {{ store(full) }}
    B tile ;;
tail_store:
    {{ store(tail) }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.plane_rows }} row ;;
    INC LR0 1 ;;
    BLT.S LR0 {{ cr.planes }} plane ;;
    HALT ;;
dense:
    LD.MULT R0 LR0 {{ cr.in0 }} ; BEQ LR3 {{ cr.last_row }} dense_single ;;
    DEC LR3 1 ;;
dense_loop:
    MULT.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
    ; LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR3 1 ; INC LR0 1 ; BLT.S LR0 {{ cr.penultimate }} dense_loop ;;
    MULT.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    HALT ;;
dense_single:
    MULT.VE LR14 CR1 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
