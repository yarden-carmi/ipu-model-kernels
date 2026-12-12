{# A query remains in R0 while packed key feature rows stream through RC. #}
{% set chunks = (s0_n + 127) // 128 %}
{% set aq = cr.qf_in0 ~ '.L' %}
{% set sq = cr.qf_out0 ~ '.L' %}
{% set uq = cr.aux ~ '.L' %}
{% set one = cr.aux ~ '.H' %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% macro number(r, n) %}
    SET {{ r }} CR0 ;;
{% for j in range(16, -1, -1) %}
{% if n >= 2 ** (j + 1) %}    ADD {{ r }} {{ r }} {{ r }} ;;
{% endif %}
{% if n // (2 ** j) % 2 %}    INC {{ r }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro lut(base) %}
    SUB LR10 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR10 ; INC LR10 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(ds, first=false) -%}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ aq }} ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro tile(tag, ds) %}
{{ tag }}:
    SET LR8 LR3 ; ADD LR9 LR4 LR7 ; SET LR10 LR11 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; DEC LR8 1 ;;
    {{ mac(ds, true) }} ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR8 1 ;;
{{ tag }}_mac:
    {{ mac(ds) }} ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR8 1 ; DEC LR10 1 ; BLT.S CR1 LR10 {{ tag }}_mac ;;
    {{ mac(ds) }} INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ sq }} {{ cr.rowbuf }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ;;
{{ number('LR6', s0_b) }}
{{ number('LR11', s0_k - 2) }}
{{ number('LR12', chunks - 1) }}
{{ number('LR15', chunks) }}
head:
    SET LR13 LR2 ;;
{{ number('LR14', s0_m) }}
query:
    LD.MULT R0 LR13 {{ cr.in0 }} ; SET LR7 CR0 ;;
{% if chunks > 1 %}
    {{ tile('full_tile', full) }}
    BLT.S LR7 LR12 full_tile ;;
{% endif %}
    {{ tile('tail_tile', tail) }}

{# Reduce the stored logits, center them, and overwrite them with exponentials. #}
    SET LR7 CR0 ;;
    LD.MULT R0 LR7 {{ cr.rowbuf }} ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ sq }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ sq }} {{ cr.rowbuf }} LR15{% else %}; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.rowbuf }}{% endif %} ;;
{% endfor %}
    {{ lut(cr.lut_exp2) }}
    LD.MULT R1 LR15 {{ cr.rowbuf }} ; SET LR7 CR0 ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    LD.MULT R0 LR7 {{ cr.rowbuf }} ;;
    MULT.VE LR0 {{ cr.beta }} 0 LR0 {{ ds }} {{ sq }} ; ACC.ADD.FIRST ;;
    MULT.EE LR1 {{ cr.beta }} 0 LR0 {{ ds }} {{ sq }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ uq }} {{ cr.rowbuf }} LR7 ;;
    INC LR7 1 ;;
{% endfor %}
    {{ lut(cr.lut_reciprocal) }}
    SET LR7 CR0 ;;
    LD.MULT R0 LR7 {{ cr.rowbuf }} ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ uq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ uq }} {{ cr.rowbuf }} LR15{% else %}; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.rowbuf }}{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR15 {{ cr.rowbuf }} ; SET LR7 CR0 ;;
{% for i in range(chunks) %}
{% set ds = tail if loop.last else full %}
    LD.MULT.CYCLIC LR7 {{ cr.rowbuf }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ uq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR7 1 ; INC LR5 1 ;;
{% endfor %}
    ADD LR13 LR13 {{ cr.astep }} ; DEC LR14 1 ; BLT.S CR1 LR14 query ;;
    ADD LR4 LR9 CR1 ; INC LR3 {{ s0_k }} ; DEC LR6 1 ; BEQ LR6 CR1 done ;;
    BLT.S LR3 LR1 head ;;
    INC LR2 1 ; DEC LR3 128 ; B head ;;
done:
    HALT ;;
