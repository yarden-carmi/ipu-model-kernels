{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro mac() %}MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% endmacro %}
{% macro chunk(width, id, more) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR1 LR7 ;;
{% if width > 1 %}
lane_{{ id }}:
    {{ mac() }} ; INC LR1 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac() }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR1 {{ 'LR2' if width == 128 else 'LR12' }} lane_{{ id }} ;;
{% endif %}
    {{ mac() }} ; INC LR1 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac() }} {% if more %}; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }}{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in1 }}{% endif %} ;;
{% endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    DEC LR7 1 ; DEC LR5 1 ; INC LR2 126 ;;
{% if s0_k % 128 > 2 %}
    INC LR12 {{ s0_k % 128 - 2 }} ;;
{% endif %}
    SET LR1 CR0 ;;
batch:
    SET LR8 LR13 ; SET LR9 LR6 ;;
    DEC LR8 1 ;;
token:
    SET LR10 LR15 ; SET LR4 CR0 ; SET LR11 CR0 ;;
    DEC LR4 1 ;;
channel:
    LD.MULT R0 LR11 {{ cr.b }} ; SET LR3 LR9 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% for i in range(s0_k // 128) %}
    {{ chunk(128, i, not loop.last or s0_k % 128 != 0) }}
{% endfor %}
{% if s0_k % 128 %}
    {{ chunk(s0_k % 128, 'tail', false) }}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.op2_const0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_op2_const0 }}.L ; ACC.ADD ; DEC LR10 1 ;;
{% if s0_n % 128 %}
    BEQ LR10 CR0 tail ;;
{% endif %}
    {{ store(f) }} ; INC LR11 1 ; BNE LR10 CR0 channel ;;
{% if s0_n % 128 %}
    B next_token ;;
tail:
    {{ store(cr.tail ~ '.L') }} ;;
next_token:
{% endif %}
    ADD LR9 LR9 {{ cr.step }} ; DEC LR8 1 ; BNE LR8 CR0 token ;;
    ADD LR6 LR6 {{ cr.pitch }} ; DEC LR14 1 ;;
    BNE LR14 CR0 batch ;;
    HALT ;;
