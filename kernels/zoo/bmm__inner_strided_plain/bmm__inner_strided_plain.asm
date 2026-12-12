{% set chunks = (s3_n + 127) // 128 %}
{% set astride = (in0_d2 + 127) // 128 %}
{% set logq = cr.scratch_formats ~ '.L' %}
{% set expq = cr.scratch_formats ~ '.H' %}
{% set one = cr.small ~ '.L' %}
{# Keep the unrounded accumulator while extracting successive NX8 digits. #}
{% macro split(ds) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ logq }} {{ cr.work }} LR8 ;;
{% for d in range(3) %}
    LD.MULT R0 LR8 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logq }} {{ cr.work }} LR8 ; INC LR8 1 ;;
{% endfor %}
{% endmacro %}
{% macro num(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(24, -1, -1) %}
{% if value // (2 ** (bit + 1)) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // (2 ** bit)) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro lut(base) %}
    SET LR10 CR0 ;;
    DEC LR10 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR10 ; INC LR10 1 ;;
{% endfor %}
{% endmacro %}
{% macro mac(ds, init='') %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD{{ init }}
{%- endmacro %}
{% macro dot(c, ds) %}
    SET LR8 LR2 ; SET LR9 LR3 ; LD.MULT R0 LR7 CR0 ;;
{% if c %}    INC LR8 {{ c }} ;;{% endif %}
    LD.MULT.CYCLIC LR8 CR0 LR0 ;;
{% if s0_k > 1 %}
    DEC LR9 1 ;;
    {{ mac(ds, '.FIRST') }} ; LD.MULT.CYCLIC LR8 CR0 LR0 ; INC LR8 {{ chunks }} ; INC LR9 1 ;;
{% if s0_k > 2 %}
    SET LR10 LR9 ;;
    INC LR10 {{ s0_k - 3 }} ;;
k_{{ c }}:
    {{ mac(ds) }} ; LD.MULT.CYCLIC LR8 CR0 LR0 ; INC LR8 {{ chunks }} ; INC LR9 1 ; BLT.S LR9 LR10 k_{{ c }} ;;
{% endif %}
{% endif %}
    {{ mac(ds, '.FIRST' if s0_k == 1 else '') }} ; LD.MULT R1 LR11 CR0 ; SET LR8 LR13 {% if s0_k > 1 %}; INC LR9 1{% endif %} ;;
    MULT.VE LR12 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; INC LR13 4 ; INC LR11 1 ;;
    {{ split(ds) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 LR14 ; SET LR2 LR13 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
{{ num('LR5', s0_b) }}
{{ num('LR12', 128) }}
{{ lut(cr.lut_exp2) }}
{{ num('LR8', 4 * chunks + 2) }}
    MULT.VE LR0 CR0 0 LR0 {{ one }} {{ logq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ logq }} {{ cr.work }} LR8 ;;
    MULT.VE LR0 CR0 0 LR0 {{ one }} {{ expq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ one }} {{ expq }} {{ cr.work }} LR8 ; INC LR8 1 ;;
head:
{{ num('LR6', s0_m) }}
    SET LR7 LR1 ;;
row:
    ADD LR11 LR4 LR15 ; SET LR13 CR0 ;;
{% for c in range(chunks) %}
    {{ dot(c, cr.widths ~ ('.H' if loop.last else '.L')) }}
{% endfor %}
    {# Center in four residual digits. The floor removes only lanes at
       least ~150 natural-log units below a possible winner. #}
    SET LR10 CR0 ;;
    INC LR10 11 ;;
refine:
    SET LR8 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ;;
{% for c in range(chunks) %}
{% set ds = cr.widths ~ ('.H' if loop.last else '.L') %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ logq }} {{ cr.work }} LR13{% else %}; LD.MULT R0 LR8 {{ cr.work }} ; INC LR8 4{% endif %} ;;
{% endfor %}
    BEQ LR10 CR0 exponentials ;;
    SET LR8 CR0 ; LD.MULT R0 LR0 {{ cr.work }} ; ADD LR11 LR13 CR1 ;;
{% for c in range(chunks) %}
{% set ds = cr.widths ~ ('.H' if loop.last else '.L') %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logq }} ; AGG.MAX{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} ;;
    MULT.VE LR0 {{ cr.neg }} 0 LR0 {{ ds }} {{ logq }} ; AGG.MAX LR0 {{ ds }} {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ one }} {{ logq }} {{ cr.work }} LR11{% else %}; LD.MULT R0 LR8 {{ cr.work }} ; INC LR8 4{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR11 {{ cr.work }} ; ADD LR9 LR11 CR1 ;;
    MULT.EE LR0 {{ cr.shrink }} 0 LR0 {{ one }} {{ logq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.floor }} 0 LR0 {{ one }} {{ logq }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ one }} {{ logq }} {{ cr.work }} LR11 ;;
    SET LR8 CR0 ;;
{% macro center(ds, coeff) %}
    LD.MULT R0 LR8 {{ cr.work }} ;;
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ ds }} {{ logq }} ; ACC.ADD.FIRST ; LD.MULT R1 LR13 {{ cr.work }} ; SET LR9 LR8 ;;
    MULT.EE LR12 {{ coeff }} 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ; LD.MULT R0 LR9 {{ cr.work }} ; INC LR9 1 ;;
{% for d in range(3) %}
    MULT.VE LR0 {{ coeff }} 0 LR0 {{ ds }} {{ logq }} ; ACC.ADD {% if loop.last %}; LD.MULT R1 LR11 {{ cr.work }}{% else %}; LD.MULT R0 LR9 {{ cr.work }} ; INC LR9 1{% endif %} ;;
{% endfor %}
{% endmacro %}
{% for c in range(chunks) %}
{% set ds = cr.widths ~ ('.H' if loop.last else '.L') %}
    {{ center(ds, 'CR1') }}
    MULT.EE LR12 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.MAX ;;
    {{ split(ds) }}
    INC LR8 1 ;;
{% endfor %}
    DEC LR10 1 ; B refine ;;
exponentials:
{{ lut(cr.lut_exp2) }}
    ADD LR11 LR13 CR1 ; SET LR8 CR0 ;;
    INC LR11 1 ;;
{% for c in range(chunks) %}
{% set ds = cr.widths ~ ('.H' if loop.last else '.L') %}
    {{ center(ds, cr.log2e) }}
    MULT.EE LR12 CR1 0 LR0 {{ ds }} {{ logq }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ expq }} {{ cr.work }} LR8 ;;
    INC LR8 4 ;;
{% endfor %}
{{ lut(cr.lut_reciprocal) }}
    SET LR11 CR0 ;;
{% for c in range(chunks) %}
{% set ds = cr.widths ~ ('.H' if loop.last else '.L') %}
    LD.MULT R0 LR11 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ expq }} ; AGG.SUM{{ '.FIRST' if loop.first else '' }} LR0 {{ ds }} ; INC LR11 4 {% if loop.last %}; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ expq }} {{ cr.work }} LR13{% endif %} ;;
{% endfor %}
    SET LR11 CR0 ; LD.MULT R1 LR13 {{ cr.work }} ;;
    INC LR13 3 ; LD.MULT R0 LR13 {{ cr.work }} ;;
    DEC LR11 4 ; DEC LR4 1 ;;
{% for c in range(chunks) %}
{% set ds = cr.widths ~ ('.H' if loop.last else '.L') %}
    LD.MULT.CYCLIC LR11 {{ cr.work }} LR0 ; INC LR11 4 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ ds }} {{ expq }} ; ACC.ADD.FIRST ;;
    MULT.EE LR0 {{ cr.floor }} 0 LR0 {{ ds }} {{ expq }} ; ACC.ADD ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ expq }} ; ACC.MAX ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endfor %}
    INC LR4 1 ;;
    INC LR7 {{ astride }} ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
{{ num('LR8', s0_k * chunks) }}
    ADD LR2 LR2 LR8 ; INC LR3 {{ s0_k }} ;;
    BLT.S LR3 LR12 head ;;
    DEC LR3 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
