{# As in the original token-first traversal, keep RHS rows resident and
   reduce each query dot directly into its output lane. The two tokens of
   a packed output group share the streamed A row. #}
{% macro dot(ra, lane, rc='LR9') -%}
    MULT.RC.VV {{ rc }} {{ ra }} 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ lane }} {{ cr.dotds }}.L
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for byte in range(4) %}
{% set digit = (value // (256 ** (3-byte))) % 256 %}
{% if byte and value >= 256 ** (4-byte) %}
{% for bit in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% endif %}
{% if digit %}
    INC {{ reg }} {{ digit }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{# Two adjacent 64-element queries share one A row. Peel the last row
   to avoid reading past the head, and store in the last dot word. #}
{% macro two_queries(pair, last, tag) %}
    {{ dot('R0', 'LR6', 'LR0') }} ; INC LR6 1 {% if not last %}; INC LR5 1 {% endif %};;
{% if pair %}
    {{ dot('R1', 'LR7', 'LR0') }} ; INC LR7 1 ;;
{% endif %}
{% if pair %}
    {{ dot('R0', 'LR6', 'LR15') }} ; INC LR6 1 ;;
    {{ dot('R1', 'LR7', 'LR15') }} ; INC LR7 1
{% else %}
    {{ dot('R0', 'LR6', 'LR15') }} ; INC LR6 1
{% endif %}
{% if not last %}
    ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; DEC LR11 2 ; BNE LR11 CR1 {{ tag }}_rows ;;
{% elif pair %}
    ; INC LR1 1 ; DEC LR8 1 ; {{ store('L') }} ; BNE LR8 CR1 pair ;;
{% else %}
    ; INC LR1 1 ; {{ store('H') }} ;;
{% endif %}
{% endmacro %}
{% macro group(pair) %}
{% set tag = 'pair' if pair else 'odd' %}
{% set two = k == 64 and m % 2 == 0 %}
{{ tag }}:
    SET LR5 LR2 ; SET LR6 CR0 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
{% if not two %}    SET LR9 LR14 ;;
{% endif %}
    SET LR11 {{ cr.m }} ; SET LR7 {{ cr.m }} ; ADD LR3 LR3 {{ cr.bstep }} ;;
    DEC LR6 1 ; DEC LR7 1 ; DEC LR11 {{ 3 if two else 1 }} ; {% if pair %}LD.MULT R1 LR3 {{ cr.in1 }}{% endif %} ;;
{% if pair %}
    ADD LR3 LR3 {{ cr.bstep }} ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% else %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if two %}
{% if m > 2 %}
{{ tag }}_rows:
    {{ two_queries(pair, false, tag) }}
{% endif %}
    {{ two_queries(pair, true, tag) }}
{% else %}
{% if m > 1 %}
{{ tag }}_query:
{% if k < 128 %}
    SET LR15 LR9 ;;
    INC LR15 {{ k }} ;;
    BGE.S LR15 LR12 {{ tag }}_wrap ;;
    {{ dot('R0', 'LR6') }} ; INC LR6 1 ;;
{% if pair %}
    {{ dot('R1', 'LR7') }} ; INC LR7 1 ;;
{% endif %}
    SET LR9 LR15 ; DEC LR11 1 ; BNE LR11 CR1 {{ tag }}_query ;;
    B {{ tag }}_last ;;
{{ tag }}_wrap:
    DEC LR15 128 ;;
{% endif %}
{% if pair %}
    {{ dot('R0', 'LR6') }} ; INC LR6 1 ; INC LR5 1 ;;
    {{ dot('R1', 'LR7') }} ; INC LR7 1 ; DEC LR11 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 {% if k >= 128 %}; BNE LR11 CR1 {{ tag }}_query {% endif %};;
{% else %}
    {{ dot('R0', 'LR6') }} ; INC LR6 1 ; INC LR5 1 ; DEC LR11 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if k < 128 %}
    SET LR9 LR15 ; BNE LR11 CR0 {{ tag }}_query ;;
{% elif pair %}
{% else %}
    BNE LR11 CR0 {{ tag }}_query ;;
{% endif %}
{% endif %}
{{ tag }}_last:
{% if pair %}
    {{ dot('R0', 'LR6') }} ; INC LR6 1 ;;
    {{ dot('R1', 'LR7') }} ; INC LR7 1 ; INC LR1 1 ; DEC LR8 1 ; {{ store('L') }} ; BNE LR8 CR1 pair ;;
{% else %}
    {{ dot('R0', 'LR6') }} ; INC LR6 1 ; INC LR1 1 ; {{ store('H') }} ;;
{% endif %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR14 CR0 ;;
    {{ imm('LR4', in1_d0*in1_d1) }}
    DEC LR1 1 ; SET LR13 {{ cr.in1_d1 }} ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR10 CR0 ;;
head:
{% if k == 64 and m % 2 == 0 %}
    SET LR15 CR0 ;;
    INC LR15 64 ;;
{% endif %}
{% if n >= 2 %}
    SET LR8 {{ cr.pairs }} ;;
    {{ group(true) }}
{% endif %}
{% if n % 2 %}
    {{ group(false) }}
{% endif %}
    DEC LR4 1 ; DEC LR13 1 ; BEQ LR4 CR1 finish ;;
    BEQ LR13 CR0 outer ;;
{% set head_step = k*m %}
{% if head_step // 128 %}
    {{ imm('LR15', head_step // 128) }}
    ADD LR2 LR2 LR15 ;;
{% endif %}
{% if head_step % 128 %}
    INC LR14 {{ head_step % 128 }} ;;
    BLT.S LR14 LR12 head ;;
    DEC LR14 128 ; INC LR2 1 ;;
{% endif %}
    B head ;;
outer:
    ADD LR10 LR10 {{ cr.aouter }} ; SET LR13 {{ cr.in1_d1 }} ; SET LR14 CR0 ;;
    SET LR2 LR10 ; B head ;;
finish:
    HALT ;;
