{# Scalar mul: scalar broadcast row in R0 (lane 0), x rows in R_CYCLIC slot 0.
   One word per row: MULT.RC.VE ; ACC.ADD.FIRST ; store ; prefetch next row
   into the same cyclic slot (read at word start) ; INC ptrs ; BLT.S. #}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set dsf = cr.ds_full ~ '.L' %}
{% set dst = cr.ds_tail ~ '.L' %}
{% set chunks = (in0_d2 + 127) // 128 %}
{% set rows = in0_d0 * in0_d1 * chunks %}
{% set tail = in0_d2 % 128 %}
{% set full_rows = rows - (1 if tail else 0) %}

    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.MULT R0 LR15 {{ cr.cst }} ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ;;
{% if full_rows == 0 %}
    MULT.RC.VE LR15 LR15 0 LR15 {{ dst }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ dst }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
{% else %}
{% if full_rows >= 2 %}
loop:
    MULT.RC.VE LR15 LR15 0 LR15 {{ dsf }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ dsf }} {{ qo }} {{ cr.out0 }} LR1
    ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ; INC LR0 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.loop_bound }} loop ;;
{% endif %}
{# last full row #}
    MULT.RC.VE LR15 LR15 0 LR15 {{ dsf }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ dsf }} {{ qo }} {{ cr.out0 }} LR1
{% if tail %}
    ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ; INC LR0 1 ; INC LR1 1 ;;
    MULT.RC.VE LR15 LR15 0 LR15 {{ dst }} {{ qi }} ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ dst }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
    ; INC LR1 1 ;;
{% endif %}
    HALT ;;
{% endif %}
