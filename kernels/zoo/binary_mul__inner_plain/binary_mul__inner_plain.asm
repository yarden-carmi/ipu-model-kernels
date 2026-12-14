{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro gather(body_label, is_full, ds, slot=false, dostore=true) %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    {% if slot %}ADDBI LRD12 {{ out0_d2 }} ;;
    {% endif %}LD.MULT R0 LR4 {{ cr.in0 }} ;;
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
    {% if dostore %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    {% endif %}{% endmacro %}

    SET LR14 CR0 ;;
    DEC LR14 1 ;;
    {% for i in range(5) %}LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ; INC LR14 1 ;;
    {% endfor %}    SET LR14 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    {# Synthesize the scalar (2^-2.5) in the input format and broadcast it in R_CYCLIC slot 0. #}
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.out0 }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {% if in0_d3 == 64 %}{{ product(cr.nx_scale, 'ADD') }}
    {% endif %}ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.out0 }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.out0 }} LR14 ;;
    SET LR14 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% macro b_tail() %}
    ADD LR1 LR1 {{ cr.plane_rows }} ;;
    INC LR7 1 ;;
    BLT.S LR7 LR15 b_loop ;;
    SET LR2 LR1 ;;
    BNE LR2 {{ cr.total_planes }} a_loop ;;
    HALT ;;
{% endmacro %}
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if out0_d2 <= 64 %}
{# Packed output: two d3 items share one 128-lane row (slots at lanes 0 and out0_d2). #}
a_loop:
    SET LR7 CR0 ; SET LR1 LR2 ;;
b_loop:
    SET LR9 CR0 ; SET LR11 CR0 ; SET LR6 CR0 ;;
pair_loop:
    ADD LR4 LR1 LR9 ;;
    {{ gather('pair0', false, tail, slot=false, dostore=false) }}
    INC LR6 1 ;;
    BEQ LR6 LR0 pair_tail ;;
    BEQ LR11 LR10 pair_wrap1 ;;
    INC LR11 1 ;;
    B pair_second ;;
pair_wrap1:
    SET LR11 CR0 ; INC LR9 1 ;;
pair_second:
    ADD LR4 LR1 LR9 ;;
    {{ gather('pair1', false, full, slot=true, dostore=true) }}
    INC LR6 1 ;;
    BEQ LR6 LR0 b_done ;;
    BEQ LR11 LR10 pair_wrap2 ;;
    INC LR11 1 ;;
    B pair_loop ;;
pair_wrap2:
    SET LR11 CR0 ; INC LR9 1 ;;
    B pair_loop ;;
pair_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
b_done:
    {{ b_tail() }}
{% else %}
a_loop:
    SET LR7 CR0 ; SET LR1 LR2 ;;
b_loop:
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
d_loop:
    SET LR8 CR0 ;;
    ADD LR4 LR1 LR9 ;;
    BEQ {{ cr.ch2m1 }} CR0 tail_chunk ;;
full_loop:
    {{ gather('gather_full', true, full) }}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.ch2m1 }} full_loop ;;
tail_chunk:
    {{ gather('gather_tail', false, tail) }}
    INC LR6 1 ;;
    BEQ LR11 LR10 d_wrap ;;
    INC LR11 1 ;;
    B d_cont ;;
d_wrap:
    SET LR11 CR0 ; INC LR9 1 ;;
d_cont:
    BNE LR6 LR0 d_loop ;;
    {{ b_tail() }}
{% endif %}
