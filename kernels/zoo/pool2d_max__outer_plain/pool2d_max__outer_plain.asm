{% set tiles = (in0_d1 + 127) // 128 %}
{% macro tap(first=false) -%}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load(ptr) -%}
    LD.MULT R0 {{ ptr }} {{ cr.in0 }}
{%- endmacro %}
{% macro store(half='L') -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full if half == 'H' else cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ;;
{% if k == 3 and padding == 1 and stride == 2 and tiles == 1 and in0_d2 == 112 and in0_d3 == 112 %}
{# Each pointer starts at the leftmost valid tap.  The first output has
   two columns; subsequent outputs have three, advancing by two. #}
{% macro rowpixel(ptrs, left=false, branch='') %}
    {% set ops = namespace(v=[]) %}
    {% for p in ptrs %}{% for j in range(2 if left else 3) %}{% set ops.v = ops.v + [(p,j)] %}{% endfor %}{% endfor %}
    {% if left %}LD.MULT R0 LR{{ ptrs[0] }} {{ cr.in0 }} ;;{% endif %}
    {% for p,j in ops.v %}
    {{ tap(loop.first) }}
    {% if not loop.last %}{% set np,nj = ops.v[loop.index] %}; LD.MULT R0 LR{{ np }} {{ cr.in0 }}{% if nj > 0 %} ; INC LR{{ np }} 1{% endif %}{% endif %}
    {% if loop.last %}; {{ store() }} ; LD.MULT R0 LR{{ ptrs[0] }} {{ cr.in0 }} ; INC LR3 1 {% if branch %}; INC LR6 1 ; BLT.S LR6 {{ cr.before_tail }} {{ branch }}{% endif %}{% endif %} ;;
    {% endfor %}
{% endmacro %}
    DEC LR3 1 ; SET LR2 {{ cr.width }} ; SET LR6 CR1 ;;
    {{ rowpixel([1,2], true) }}
top_cols:
    {{ rowpixel([1,2], false, 'top_cols') }}
    INC LR1 1 ; INC LR2 1 ; SET LR13 CR1 ;;
    INC LR13 1 ;;
    ADD LR4 LR2 {{ cr.width }} ; SET LR6 CR1 ;;
middle_rows:
    {{ rowpixel([1,2,4], true) }}
middle_cols:
    {{ rowpixel([1,2,4], false, 'middle_cols') }}
    ADD LR1 LR1 {{ cr.width }} ; ADD LR2 LR2 {{ cr.width }} ; ADD LR4 LR4 {{ cr.width }} ;;
    INC LR1 1 ; INC LR2 1 ; INC LR4 1 ;;
    INC LR13 1 ; SET LR6 CR1 ; BLT.S LR13 {{ cr.outheight }} middle_rows ;;
{% elif k == 2 and padding == 0 and stride == 2 and tiles == 1 %}
{# Carry the next window's first tap in R0 across the loop backedge.
   The row tail omits that load so it never reads past the tensor. #}
{% macro fast_pixel(next, branch=false) %}
    {{ tap(true) }} ; {{ load('LR1') }} ; INC LR1 1 ;;
    {{ tap() }} ; {{ load('LR2') }} ; INC LR1 1 ;;
    {{ tap() }} ; {{ load('LR2') }} ; INC LR2 1 {% if branch %}; INC LR6 1{% endif %} ;;
    {{ tap() }} ; {{ store() }} ; INC LR2 1 ; INC LR3 1 {% if next %}; {{ load('LR1') }}{% else %}; INC LR13 1{% endif %}{% if branch %} ; BLT.S LR6 {{ cr.before_tail }} fast_column{% endif %} ;;
{% endmacro %}
    DEC LR3 1 ;;
fast_row:
    SET LR6 CR0 ; ADD LR2 LR1 {{ cr.pitch }} ; {{ load('LR1') }} ;;
    {% if out0_d3 <= 32 %}
    {% for x in range(out0_d3) %}{{ fast_pixel(not loop.last) }}{% endfor %}
    {% else %}
fast_column:
    {{ fast_pixel(true, true) }}
    {{ fast_pixel(false) }}
    {% endif %}
    SET LR1 LR2 ; BLT.S LR13 {{ cr.outheight }} fast_row ;;
{% else %}
{# Same clipped tap bounds as the scalar gather, now advancing by a
   channel block at each tap and reducing all its lanes in parallel. #}
{% macro gather(first) %}
    SET LR9 LR12 ; SET LR15 LR11 ;;
    {{ load('LR15') }} ;;
    {{ tap(first) }} ; INC LR15 {{ tiles }} ; INC LR9 1 ;;
    {% for j in range(k - 1) %}
    BGE.S LR9 LR10 gather_end_{{ first }} ;;
    {{ load('LR15') }} ;;
    {{ tap() }} ; INC LR15 {{ tiles }} ; INC LR9 1 ;;
    {% endfor %}
gather_end_{{ first }}:
    INC LR7 1 ; ADD LR11 LR11 {{ cr.pitch }} ;;
{% endmacro %}
    SET LR2 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ; DEC LR1 {{ padding * in0_d3 * tiles }} ;;{% endif %}
row:
    SET LR5 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    {% if padding %}DEC LR5 {{ padding }} ; DEC LR6 {{ padding * tiles }} ;;{% endif %}
column:
    SET LR12 LR5 ; SET LR10 LR5 ; SET LR14 LR6 ;;
    INC LR10 {{ k }} ;;
    BGE.S LR12 LR0 x_start_ok ;;
    SET LR12 CR0 ; SET LR14 CR0 ;;
x_start_ok:
    BGE.S {{ cr.width }} LR10 x_end_ok ;;
    SET LR10 {{ cr.width }} ;;
x_end_ok:
    SET LR8 LR2 ;;
    INC LR8 {{ k }} ;;
    BGE.S {{ cr.height }} LR8 y_end_ok ;;
    SET LR8 {{ cr.height }} ;;
y_end_ok:
    {% if tiles > 1 %}SET LR4 CR0 ;;{% endif %}
    {% if tiles > 1 %}channel_block:{% endif %}
    SET LR7 LR2 ; ADD LR11 LR1 LR14 ;;
    BGE.S LR7 LR0 y_start_ok ;;
    SET LR7 CR0 ; SET LR11 LR14 ;;
y_start_ok:
    {{ gather(true) }}
    BGE.S LR7 LR8 pixel_done ;;
tap_row:
    {{ gather(false) }}
    BLT.S LR7 LR8 tap_row ;;
pixel_done:
    {% if tiles > 1 %}
    INC LR4 1 ; INC LR14 1 ;;
    BGE.S LR4 {{ cr.blocks }} last_block ;;
    {{ store('H') }} ;;
    INC LR3 1 ; B channel_block ;;
last_block:
    {% endif %}
    {{ store() }} ; INC LR5 {{ stride }} ; INC LR6 {{ stride * tiles }} ;;
    {# LR5 is the signed window origin; compare after shifting by padding. #}
    SET LR15 LR5 ; INC LR3 1 ;;
    {% if padding %}INC LR15 {{ padding }} ;;{% endif %}
    BLT.S LR15 {{ cr.xlimit }} column ;;
    INC LR1 {{ stride * in0_d3 * tiles }} ; INC LR2 {{ stride }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.outheight }} row ;;
{% endif %}
    HALT ;;
