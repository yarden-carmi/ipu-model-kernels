{% set chunks = (s0_n + 127) // 128 %}
{% set one = cr.margin ~ '.H' %}
{% set q = cr.scratch_qf ~ '.L' %}
{% set uq = cr.scratch_qf ~ '.H' %}
{% set act = act_out0 | default('identity') %}
{% macro num(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for s in [21,14,7,0] %}
{% if n//(128*2**s) %}{% for bit in range(7) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}{% endif %}
{% if (n//2**s)%128 %}    INC {{ reg }} {{ (n//2**s)%128 }} ;;
{% endif %}{% endfor %}
{% endmacro %}
{% macro lut(table) %}
    SET LR14 CR0 ;;
    DEC LR14 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR14 ; INC LR14 1 ;;
{% endfor %}
{% endmacro %}
{% macro split(ds) %}
    {# The accumulator retains each residual after the store. #}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR7 ;;
{% for d in range(3) %}
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.work }} LR7 ; INC LR7 1 ;;
{% endfor %}
    INC LR7 1 ;;
{% endmacro %}
{% macro tile(c, ds) %}
    SET LR9 LR2 ; SET LR10 CR0 ;;
    DEC LR9 {{ chunks - c }} ; DEC LR10 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 {{ chunks }} ;;
{% if s0_k > 1 %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 {{ chunks }} ;;
{% endif %}
{% if s0_k > 2 %}
mac_{{ c }}:
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 {{ chunks }} ; BLT.S LR10 LR15 mac_{{ c }} ;;
{% endif %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD{% if s0_k == 1 %}.FIRST{% endif %} ; LD.MULT R1 LR6 {{ cr.bias }} ; INC LR10 1 ;;
    MULT.VE LR8 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R1 LR6 {{ cr.bias }} ; INC LR6 1 ;;
    MULT.VE LR8 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; INC LR6 1 ;;
    {{ split(ds) }}
{% endmacro %}
{# Read the hi digit, remove the shift, then reintroduce the low digits. #}
{% macro centered(ds, kind) %}
{% set factor = cr.log2e if kind == 'final' else 'CR1' %}
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 {{ factor }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.work }} ; INC LR7 1 ;;
    MULT.EE LR8 {{ factor }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
{% if kind == 'init' %}
    LD.MULT R1 LR9 {{ cr.work }} ;;
    MULT.EE LR8 {{ cr.margin }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R1 LR10 {{ cr.work }} ;;
    MULT.EE LR8 {{ cr.margin }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ; LD.MULT R1 LR13 {{ cr.work }} ;;
{% elif kind == 'final' %}
    MULT.EE LR8 {{ factor }} 0 LR0 {{ ds }} {{ q }} ; ACC.SUB ;;
{% else %}
    MULT.EE LR8 {{ cr.margin }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD ;;
{% endif %}
{% for d in range(3) %}
    MULT.VE LR0 {{ factor }} 0 LR0 {{ ds }} {{ q }} ; ACC.ADD{% if not loop.last %} ; LD.MULT R0 LR7 {{ cr.work }} ; INC LR7 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro scanmax(stride, base) %}
    SET LR7 {{ base }} ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
{% for c in range(chunks) %}
{% set ds = cr.width ~ ('.H' if loop.last else '.L') %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }}{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR13{% else %} ; LD.MULT R0 LR7 {{ cr.work }} ; INC LR7 {{ stride }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro recenter(kind) %}
    SET LR7 CR0 ; SET LR12 LR13 ; LD.MULT R1 LR13 {{ cr.work }} ;;
    DEC LR12 {{ chunks }} ;;
{% for c in range(chunks) %}
{% set ds = cr.width ~ ('.H' if loop.last else '.L') %}
    {{ centered(ds, kind) }}
    LD.MULT R1 LR11 {{ cr.bias }} ; DEC LR7 3 ;;
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX ; ACTIVATE.QUANTIZE relu {{ ds }} {{ q }} {{ cr.work }} LR12 ;;
    {{ split(ds) }}
    LD.MULT R1 LR13 {{ cr.work }} ; INC LR12 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{ num('LR8',128) }}
{{ num('LR15',s0_k-3) if s0_k > 2 else '' }}
{{ num('LR3',s0_b) }}
{{ num('LR13',5*chunks) }}
{{ num('LR11',2*s0_m*chunks) }}
head:
{{ num('LR4',s0_m) }}
    SET LR6 CR0 ;;
row:
    SET LR7 CR0 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% for c in range(chunks) %}
{{ tile(c, cr.width ~ ('.H' if loop.last else '.L')) }}
{% endfor %}
{{ scanmax(4, 'CR0') }}
    ADD LR9 LR13 CR1 ; ADD LR10 LR13 CR1 ; LD.MULT R1 LR13 {{ cr.work }} ;;
    INC LR10 1 ; MULT.EE LR8 CR1 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu {{ one }} {{ q }} {{ cr.work }} LR9 ;;
    MULT.EE LR8 CR1 0 LR0 {{ one }} {{ q }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE relu {{ one }} {{ q }} {{ cr.work }} LR10 ;;
{{ recenter('init') }}
{{ num('LR14',13) }}
refine:
    SET LR12 LR13 ;;
    DEC LR12 {{ chunks }} ;;
{{ scanmax(1, 'LR12') }}
{{ recenter('refine') }}
    DEC LR14 1 ; BNE LR14 CR1 refine ;;
    SET LR12 LR13 ;;
    DEC LR12 {{ chunks }} ;;
{{ scanmax(1, 'LR12') }}
{{ lut(cr.lut_exp2) }}
    SET LR7 CR0 ; SET LR12 CR0 ; LD.MULT R1 LR13 {{ cr.work }} ;;
{% for c in range(chunks) %}
{% set ds = cr.width ~ ('.H' if loop.last else '.L') %}
    {{ centered(ds, 'final') }}
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ uq }} {{ cr.work }} LR12 ;;
    INC LR7 1 ; INC LR12 1 ;;
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR7 CR0 ;;
{% for c in range(chunks) %}
{% set ds = cr.width ~ ('.H' if loop.last else '.L') %}
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ uq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }}{% if loop.last %} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ uq }} {{ cr.work }} LR13{% endif %} ; INC LR7 1 ;;
{% endfor %}
{% if act in ['exp2', 'rsqrt'] %}{{ lut(cr['lut_' ~ act]) }}{% endif %}
    SET LR7 CR0 ; LD.MULT R1 LR13 {{ cr.work }} ;;
{% for c in range(chunks) %}
{% set ds = cr.width ~ ('.H' if loop.last else '.L') %}
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ uq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ uq }} {{ cr.work }} LR12 ;;
    LD.MULT R0 LR12 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ uq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR7 1 ;;
{% endfor %}
{% if s0_b > 127 %}
{{ num('LR12',s0_b) }}
    ADD LR1 LR1 LR12 ; DEC LR4 1 ; BNE LR4 CR1 row ;;
{% else %}
    INC LR1 {{ s0_b }} ; DEC LR4 1 ; BNE LR4 CR1 row ;;
{% endif %}
{{ num('LR12',s0_b * s0_m - 1) }}
    SUB LR1 LR1 LR12 ;;
{{ num('LR12',in1_d3 * ((in1_d2+127)//128)) }}
    ADD LR2 LR2 LR12 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    HALT ;;
