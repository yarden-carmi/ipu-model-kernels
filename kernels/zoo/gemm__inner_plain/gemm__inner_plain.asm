{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set q = cr.qf_norm ~ '.L' %}
{% set tiles = s0_n // 128 %}
{% macro ve(op, fmt=q, scalar='CR1', slot='') -%}
MULT.{{ 'RC.' if slot else '' }}VE {{ slot or 'LR0' }} {{ scalar }} 0 LR0 {{ ds }} {{ fmt }} ; {{ op }}
{%- endmacro %}
{% macro vv(slot, op) -%}
MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ q }} ; {{ op }}
{%- endmacro %}
{% macro store(ptr, act='identity') -%}
ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }}
{%- endmacro %}
{% macro split(ptr, count) %}
    {{ store(ptr) }} ;;
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    INC {{ ptr }} 1 ;;
{% for i in range(1,count) %}
    {{ ve('ACC.SUB') }} ; {{ store(ptr) }} ;;
{% if not loop.last %}    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;; INC {{ ptr }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro ptr(reg, offset) %}
    SET {{ reg }} CR0 ;;
{% if offset %}    INC {{ reg }} {{ offset }} ;;{% endif %}
{% endmacro %}
{% macro coeff(slot) -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro mac(slot, lane, op='ACC.ADD') -%}
{{ ve(op, qi, lane, slot) }}
{%- endmacro %}
{% macro average(dest, eps=false) %}
    {{ split('LR4',3) }}
    SET LR5 CR0 ;;
{% for i in range(3) %}
    LD.MULT.CYCLIC LR5 {{ cr.norm }} LR0 ; SET LR4 CR0 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR5 1 ;;
{% for j in range(3) %}
    {{ ve('ACC.ADD.FIRST' if i == 0 and j == 0 else 'ACC.ADD', scalar='LR0', slot='LR0') }}{% if not loop.last %} ; LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% if eps %}
    LD.MULT R0 LR5 {{ cr.norm }} ;;
    {{ ve('ACC.ADD') }} ;;
{% endif %}
    {{ ptr('LR4',dest) }}
    {{ split('LR4', 3) }}
{% endmacro %}

    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} CR0 LR1 ;;
{% endfor %}
    SET LR1 CR0 ; SET LR10 CR0 ;;
    INC LR1 128 ; INC LR10 {{ tiles }} ;;
row:
    SET LR4 CR0 ; SET LR6 LR10 ; SET LR11 LR13 ;;
    DEC LR4 1 ;;
    {{ ptr('LR9',16) }}
tile:
    SET LR2 LR12 ; SET LR7 {{ cr.blocks }} ; {{ coeff('LR0') }} ;;
    DEC LR2 1 ;;
    {{ mac('LR0', 'CR1', 'ACC.ADD.FIRST') }} ; {{ coeff('LR0') }} ;;
block:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ; INC LR2 1 ;;
    DEC LR3 1 ;;
lane:
    {{ mac('LR0', 'LR3') }} ; {{ coeff('LR0') }} ; INC LR3 1 ; BLT.S LR3 {{ cr.last }} lane ;;
    DEC LR7 1 ; BNE LR7 CR1 block ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ; INC LR11 1 ; DEC LR4 1 ;;
    {{ ve('ACC.ADD', qr) }} ;;
    {{ split('LR9',3) }}
    INC LR9 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    ADD LR12 LR2 CR1 ;;

{# Reduce the split residual sum, then broadcast its mean. #}
    {{ ptr('LR9',15) }}
    SET LR6 LR10 ; {{ ve('ACC.ADD.FIRST',q,'CR0') }} ;;
sum:
{% for i in range(3) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ; INC LR9 1 ;;
    {{ ve('AGG.SUM LR0 ' ~ ds) }}{% if loop.last %} ; DEC LR6 1 ; BNE LR6 CR1 sum{% endif %} ;;
{% endfor %}
    SET LR4 CR0 ;;
    {{ average(3) }}
    {{ ptr('LR4',3) }}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR0 ; SET LR8 CR0 ;;
    ADD LR8 LR1 LR1 ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR1 ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR8 ; INC LR4 1 ;;
    {{ ptr('LR9',16) }}
    SET LR6 LR10 ;;
center:
    SUB LR4 LR9 CR1 ;;
{% for i in range(3) %}
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    {{ ve('ACC.ADD.FIRST' if loop.first else 'ACC.ADD') }} ;;
{% endfor %}
{% for slot in ['LR0','LR1','LR8'] %}
    {{ ve('ACC.SUB', slot=slot) }} ;;
{% endfor %}
    {{ split('LR9',3) }}
    INC LR9 1 ; DEC LR6 1 ; BNE LR6 CR1 center ;;

{# Sum centered squares with cross terms before division by channel count. #}
    {{ ptr('LR9',15) }}
    SET LR6 LR10 ; {{ ve('ACC.ADD.FIRST',q,'CR0') }} ;;
variance:
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ; INC LR9 1 ;;
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ q }} ; AGG.SUM LR0 {{ ds }} ; LD.MULT R0 LR9 {{ cr.tmp }} ; INC LR9 1 ;;
    {{ vv('LR0','AGG.SUM LR0 ' ~ ds) }} ;;
    {{ vv('LR0','AGG.SUM LR0 ' ~ ds) }} ; LD.MULT R0 LR9 {{ cr.tmp }} ; INC LR9 1 ;;
    {{ vv('LR0','AGG.SUM LR0 ' ~ ds) }} ;;
    {{ vv('LR0','AGG.SUM LR0 ' ~ ds) }} ; DEC LR6 1 ; BNE LR6 CR1 variance ;;
    SET LR4 CR0 ;;
    {{ average(6,true) }}

{# Reconstruct variance and refine the quantized LUT seed with Newton. #}
    {{ ptr('LR4',5) }}
{% for i in range(3) %}
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    {{ ve('ACC.ADD.FIRST' if loop.first else 'ACC.ADD') }}{% if loop.last %} ; INC LR4 1 ; {{ store('LR4','rsqrt') }}{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR8 ;;
    {{ ptr('LR4',5) }}
{% for i in range(3) %}
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    {{ vv('LR8','ACC.ADD.FIRST' if loop.first else 'ACC.ADD') }} ;;
{% endfor %}
    INC LR4 2 ;;
    {{ split('LR4',3) }}
    DEC LR4 3 ;;
{% for i in range(3) %}
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    {{ vv('LR8','ACC.ADD.FIRST' if loop.first else 'ACC.ADD') }} ;;
{% endfor %}
    INC LR4 1 ;;
    {{ split('LR4',3) }}
    DEC LR4 3 ;;
{% for i in range(3) %}
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    {{ vv('LR8','ACC.ADD.FIRST' if loop.first else 'ACC.ADD') }} ;;
{% endfor %}
    DEC LR4 2 ;;
    {{ split('LR4',3) }}
    DEC LR4 3 ;;
    {{ ve('ACC.ADD.FIRST',scalar='CR1',slot='LR8') }} ;;
    {{ ve('ACC.ADD',scalar=cr.half,slot='LR8') }} ;;
{% for i in range(3) %}
    LD.MULT R0 LR4 {{ cr.tmp }} ; INC LR4 1 ;;
    {{ ve('ACC.SUB',scalar=cr.half) }} ;;
{% endfor %}
    {{ ptr('LR4',6) }}
    {{ split('LR4',3) }}
    DEC LR4 3 ;;
{% for slot in ['LR0','LR1','LR8'] %}
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} {{ slot }} ; INC LR4 1 ;;
{% endfor %}
    {{ ptr('LR9',15) }}
    {{ ptr('LR5',3) }}
    SET LR6 LR10 ;;
affine:
{% for i in range(2) %}
    LD.MULT R0 LR5 {{ cr.norm }} ; INC LR5 1 ;;
{% for slot in ['LR0','LR1','LR8'] %}
    {{ vv(slot,'ACC.ADD.FIRST' if i == 0 and loop.first else 'ACC.ADD') }} ;;
{% endfor %}
{% endfor %}
    {{ ptr('LR4',9) }}
    {{ split('LR4',2) }}
    ADD LR7 LR1 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR7 ; DEC LR4 1 ;;
{% for i in range(3) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ; INC LR9 1 ;;
    {{ vv('LR7','ACC.ADD.FIRST' if loop.first else 'ACC.ADD') }} ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR7 ; INC LR4 1 ;;
    {{ vv('LR7','ACC.ADD') }} ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR7 ; DEC LR4 1 ;;
{% endfor %}
{% for i in range(2) %}
    LD.MULT R0 LR5 {{ cr.norm }} ; INC LR5 1 ;;
    {{ ve('ACC.ADD') }}{% if loop.last %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR6 1 ; BNE LR6 CR1 affine{% endif %} ;;
{% endfor %}
    DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
