{% set gd = cr.gemm_ds ~ '.L' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set bq = cr.qf_in1 ~ '.L' %}
{% set pack = 128 // out0_d3 %}
{% set rows = (out0_d2 + pack - 1) // pack %}
{% set next_row = '; INC LR5 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR9 ' ~ cr.in1 ~ ' LR0' %}
{% set end_channel = '; INC LR5 1 ; INC LR7 1' %}
{% macro mac(src, acc='ACC.ADD') %}
    MULT.RC.VE LR0 {{ src }} 0 LR0 {{ gd }} {{ iq }} ; {{ acc }}
{%- endmacro %}
{% macro gate(ds) %}
    ACTIVATE.QUANTIZE generic {{ ds }} {{ bq }} {{ cr.gate }} LR0 ; B gate_ready ;;
{% endmacro %}
{% macro product(ds, extra='') %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ gd }} {{ bq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR1 ; INC LR1 1 ;;
{% endfor %}
    DEC LR5 1 ;;
tile:
    SET LR2 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.coeff }} LR0 ; INC LR3 1 ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; LD.MULT.CYCLIC LR3 {{ cr.coeff }} LR0 ; INC LR3 1 ;;
    {{ mac('CR1') }} ;;
tap:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.coeff }} LR0 ; INC LR3 1 ;;
    {{ mac('LR0') }} ; LD.MULT.CYCLIC LR3 {{ cr.coeff }} LR0 ; INC LR3 1 ;;
    {{ mac('LR0') }} ; INC LR2 1 ; BLT.S LR2 {{ cr.k_last }} tap ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ;;
    {{ mac('CR1') }} ; ACTIVATE.QUANTIZE relu6 {{ gd }} {{ cr.clip_q }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ gd }} {{ cr.clip_q }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ;;
    {{ mac('CR1', 'ACC.SUB') }} ;;
{% if s0_n % 128 and s0_n > 128 %}
    SET LR8 LR7 ; INC LR8 128 ;;
    BLT.S LR8 {{ cr.s0_n }} full_gate ;;
{% endif %}
{% if s0_n % 128 %}
    {{ gate(cr.gemm_ds ~ '.H') }}
{% endif %}
{% if s0_n >= 128 %}
full_gate:
    {{ gate(gd) }}
{% endif %}
gate_ready:
    LD.MULT R0 LR0 {{ cr.gate }} ;;
channel:
{# Pack complete scanlines within a channel, never across channels. #}
{% if rows <= 32 %}
    ADD LR9 LR5 CR1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
{% for row in range(rows) %}
    {{ product(cr.spatial ~ ('.H' if loop.last else '.L'), end_channel if loop.last else next_row) }}
{% endfor %}
{% else %}
{% if out0_d2 >= pack %}
    ADD LR8 LR5 LR13 ;;
    SET LR9 LR5 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ;;
{% if out0_d2 // pack > 1 %}
    DEC LR8 2 ;;
plane:
    {{ product(cr.spatial ~ '.L', '; INC LR5 1 ; INC LR9 1 ; LD.MULT.CYCLIC LR9 ' ~ cr.in1 ~ ' LR0 ; BLT.S LR5 LR8 plane') }}
{% endif %}
    {{ product(cr.spatial ~ '.L', '; INC LR5 1') }}
{% endif %}
{% if out0_d2 % pack %}
    SET LR9 LR5 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ;;
    {{ product(cr.spatial ~ '.H', '; INC LR5 1') }}
{% endif %}
    INC LR7 1 ;;
{% endif %}
    {% if s0_n > 128 %}
    INC LR6 1 ; BEQ LR7 {{ cr.s0_n }} finish ;;
    BNE LR6 LR15 channel ;;
    B tile ;;
    {% else %}
    INC LR6 1 ; BLT.S LR7 {{ cr.s0_n }} channel ;;
    {% endif %}
finish:
    HALT ;;
