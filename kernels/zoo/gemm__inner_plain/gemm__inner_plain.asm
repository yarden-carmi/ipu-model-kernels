{% set f = cr.ds ~ '.L' %}
{% set one = cr.ds ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_aff ~ '.L' %}
{% macro vec(op='ADD', fmt=q, ds=f, scalar='CR1') %}
MULT.VE LR0 {{ scalar }} 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro elt(slot, op='ADD', ds=f) %}
MULT.EE {{ slot }} CR1 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }}
{%- endmacro %}
{% macro store(base, ptr, ds=f, act='identity', fmt=q) %}
ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }} {{ base }} {{ ptr }}
{%- endmacro %}
{% macro split(base, ptr, ds=f) %}
    {{ store(base, ptr, ds) }} ;;
    LD.MULT R0 {{ ptr }} {{ base }} ;;
    {{ vec('SUB', ds=ds) }} ; INC {{ ptr }} 1 ; {{ store(base, ptr, ds) }} ;;
{% endmacro %}
{% macro mac(prefetch=true) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR4 1{% if prefetch %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}
{%- endmacro %}
{% macro next_tile(label, start=false) %}
    {% if start %}SET LR14 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;; INC LR14 8 ;;{% endif %}
    {# LR10 holds the tile count throughout the launch. #}
    {% if not start %}INC LR12 1 ;; BLT.S LR12 LR10 {{ label }} ;;{% endif %}
{% endmacro %}
{% macro average() %}
    {{ split(cr.tmp, 'LR1', one) }}
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR0 {{ cr.norm }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR13 LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.norm }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VE LR13 LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ; SET LR1 CR0 ;;
    INC LR13 128 ; INC LR1 2 ;;
    BEQ LR15 LR1 row ;;
    INC LR1 1 ;;
    BEQ LR15 LR1 row ;;
load_table:
    SET LR1 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR1 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR1 ;;
{% endfor %}
row:
    SET LR4 CR0 ;;
    {{ next_tile('tile', true) }}
tile:
    SET LR2 LR8 ; SET LR1 CR0 ; {{ vec('ADD.FIRST', scalar='CR0') }} ;;
    INC LR1 126 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
{% for j in range(s0_k // 128) %}
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
dot_{{ j }}:
    {{ mac() }} ; BLT.S LR3 LR1 dot_{{ j }} ;;
    {{ mac(not loop.last) }} ; INC LR2 1 ;;
{% if not loop.last %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 2 ;;
    BEQ LR15 CR0 final_tile ;;
    BEQ LR15 LR1 save_partial ;;
{% for i in range(2) %}
    {% if i %}INC LR7 1 ;{% endif %} LD.MULT R0 LR7 {{ cr.partial }} ;;
    {{ vec() }} ;;
{% endfor %}
    DEC LR7 1 ; BNE LR15 CR1 save_partial ;;
    INC LR7 2 ;;
final_tile:
    ADD LR11 LR12 LR12 ;;
    ADD LR11 LR11 LR12 ;;
    ADD LR11 LR11 LR11 ;;
{% for i in range(2) %}
    {% if i %}INC LR11 1 ;{% endif %} LD.MULT R0 LR11 {{ cr.aff }} ;;
    {{ vec() }} ;;
{% endfor %}
    ADD LR1 LR6 LR12 ;;
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    {{ vec(fmt=cr.qf_in1 ~ '.L') }} ;;
    {{ split(cr.tmp, 'LR14') }}
    B tile_end ;;
save_partial:
    {{ split(cr.partial, 'LR7') }}
    INC LR7 1 ;;
tile_end:
    INC LR14 1 ;;
    {{ next_tile('tile') }}
    SET LR8 LR2 ; SET LR1 CR0 ;;
    INC LR1 2 ;;
    BGE.S LR15 LR1 next_row ;;

    {# Reduce the two-piece residual rows to a scalar mean. #}
    {{ next_tile('sum_row', true) }}
    {{ vec('ADD.FIRST', scalar='CR0') }} ;;
sum_row:
{% for i in range(2) %}
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR14 1 ;;
{% endfor %}
    {{ next_tile('sum_row') }}
    SET LR1 CR0 ;;
    {{ average() }}
    SET LR1 CR0 ;;
    INC LR1 1 ;;
    {{ split(cr.tmp, 'LR1', one) }}

    {{ next_tile('center_row', true) }}
center_row:
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    {{ vec('ADD.FIRST') }} ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    {{ vec() }} ; SET LR1 CR1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ elt('LR0', 'SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ; DEC LR14 1 ;;
    {{ elt('LR0', 'SUB') }} ;;
    {{ split(cr.tmp, 'LR14') }}
    INC LR14 1 ;;
    {{ next_tile('center_row') }}

    {{ next_tile('var_row', true) }}
    {{ vec('ADD.FIRST', scalar='CR0') }} ;;
var_row:
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR13 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
    MULT.RC.VS LR13 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR14 1 ;;
    {{ next_tile('var_row') }}
    SET LR1 CR0 ;;
    {{ average() }}
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.norm }} ;;
    {{ vec(ds=one) }} ; INC LR1 1 ; {{ store(cr.tmp, 'LR1', one, 'rsqrt') }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    INC LR1 1 ;;
    {{ split(cr.tmp, 'LR1', one) }}
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
    ADD LR2 LR13 LR13 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR2 ;;
    MULT.RC.VS LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ;;
    {{ split(cr.tmp, 'LR1', one) }}
    {# Twice the Newton correction: 3 - variance * seed². #}
    ADD LR3 LR2 LR13 ; SET LR4 CR0 ;;
    INC LR4 4 ; LD.MULT R0 LR4 {{ cr.norm }} ;;
    {{ elt('LR0', 'ADD.FIRST', one) }} ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
{% for p in range(2) %}
{% for src in ['LR13', 'LR2'] %}
    MULT.RC.VE {{ src }} LR0 0 LR0 {{ one }} {{ q }} ; ACC.SUB{% if p == 0 and loop.last %} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{% endfor %}
    SET LR1 CR0 ;;
    INC LR1 1 ;;
    {{ split(cr.tmp, 'LR1', one) }}
    DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ one }} {{ q }} ; ACC.ADD ; DEC LR1 1 ;;
    {{ split(cr.tmp, 'LR1', one) }}
    DEC LR1 1 ; LD.MULT R1 LR1 {{ cr.tmp }} ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {# Broadcast the two scalar pieces into separate cyclic rows. #}
{% for scalar in ['LR13', 'LR0'] %}
    {{ elt(scalar, 'ADD.FIRST') }} ; {{ store(cr.tmp, 'LR1') }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} {{ ['LR13', 'LR2'][loop.index0] }} ;;
{% endfor %}
    {{ next_tile('affine', true) }}
    INC LR11 2 ;;
affine:
    {% for i in range(2) %}
    LD.MULT R0 LR11 {{ cr.aff }} ;;
    {% for slot in ['LR13', 'LR2'] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %} ;;
    {% endfor %}
    INC LR11 1 ;;
    {% endfor %}
    SET LR1 CR0 ;;
    {{ split(cr.tmp, 'LR1') }}
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
    {% for i in range(2) %}
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    INC LR14 1 ;;
    {% for slot in ['LR0', 'LR3'] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i == 0 and loop.first %}.FIRST{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% for i in range(2) %}
    LD.MULT R0 LR11 {{ cr.aff }} ;;
    {{ vec() }} ; INC LR11 1 ;;
    {% endfor %}
    {{ store(cr.out0, 'LR6', f, act_out0 | default('identity'), cr.qf_out0 ~ '.L') }} ;;
    INC LR6 1 ; INC LR11 2 ;;
    {{ next_tile('affine') }}
next_row:
    DEC LR9 1 ;;
    BNE LR9 CR0 row ;;
    HALT ;;
