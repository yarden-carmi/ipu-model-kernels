{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro gather(body_label, is_full, ds) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR5 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADD LR4 LR4 {{ cr.ch3 }} ;;
    {% if not is_full %}BNE {{ cr.lastm1 }} CR0 load1_{{ body_label }} ;;
    B done_{{ body_label }} ;;
    load1_{{ body_label }}:
    {% endif %}LD.MULT R0 LR4 {{ cr.in0 }} ;;
    {% if is_full %}SET LR5 LR10 ;;
    {% else %}SET LR5 {{ cr.lastm1 }} ;;
    {% endif %}DEC LR5 1 ;;
    BNE LR5 CR0 {{ body_label }} ;;
    B final_{{ body_label }} ;;
    {{ body_label }}:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADDBI LRD12 1 ; ADD LR4 LR4 {{ cr.ch3 }} ; DEC LR5 1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S CR1 LR5 {{ body_label }} ;;
    final_{{ body_label }}:
    MULT.RC.VE LR14 LR11 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD12 7 ; ADDBI LRD12 1 ; ADD LR4 LR4 {{ cr.ch3 }} ;;
    done_{{ body_label }}:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
{% endmacro %}

    SET LR14 CR0 ;;
    DEC LR14 1 ;;
    {% for i in range(5) %}LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ; INC LR14 1 ;;
    {% endfor %}    SET LR14 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    {# Synthesize the scalar (2^-2.5) in the input format and broadcast it in R_CYCLIC slot 0. #}
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
    SET LR14 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
a_loop:
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
d_loop:
    SET LR1 LR2 ; SET LR7 CR0 ;;
b_loop:
    SET LR8 CR0 ;;
    ADD LR4 LR1 LR9 ;;
    BEQ {{ cr.ch2m1 }} CR0 tail_chunk ;;
full_loop:
    {{ gather('gather_full', true, full) }}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.ch2m1 }} full_loop ;;
tail_chunk:
    {{ gather('gather_tail', false, tail) }}
    ADD LR1 LR1 {{ cr.plane_rows }} ;;
    INC LR7 1 ;;
    BLT.S LR7 LR15 b_loop ;;
    INC LR6 1 ;;
    BEQ LR11 LR10 d_wrap ;;
    INC LR11 1 ;;
    B d_cont ;;
d_wrap:
    SET LR11 CR0 ; INC LR9 1 ;;
d_cont:
    BNE LR6 LR0 d_loop ;;
    SET LR2 LR1 ;;
    BNE LR2 {{ cr.total_planes }} a_loop ;;
    HALT ;;
