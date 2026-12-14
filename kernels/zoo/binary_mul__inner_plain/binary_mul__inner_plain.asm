{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.H' %}
{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR12 {{ cr.in0 }} ;;
    INC.MODP2 LR12 CR0 5 ;;
    BGE.S LR12 {{ cr.c11 }} start0 ;;
    SET LR1 LR11 ;;
    B start1 ;;
start0:
    SET LR1 CR0 ;;
start1:
{% if out0_d3 <= 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR1 1 ; INC LR2 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.nrows }} start1 ;;
    HALT ;;
{% else %}
    SET LR4 CR0 ;;
    SET LR7 {{ cr.chunks }} ;;
    DEC LR7 1 ;;
d1loop:
    SET LR5 CR0 ;;
d2loop:
    SET LR6 CR0 ;;
    BEQ LR6 LR7 tail ;;
full:
    {{ row(cr.ds_pair ~ '.H') }}
    INC LR1 1 ; INC LR2 1 ; INC LR6 1 ;;
    BLT.S LR6 LR7 full ;;
tail:
    {{ row(cr.ds_pair ~ '.L') }}
    INC LR1 1 ; INC LR2 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.out0_d2 }} d2loop ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.out0_d1 }} d1loop ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d0 }} next_d0 ;;
    HALT ;;
next_d0:
    ADD LR1 LR1 LR10 ;;
    B d1loop ;;
{% endif %}
