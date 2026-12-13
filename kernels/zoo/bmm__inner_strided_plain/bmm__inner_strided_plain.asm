{# Keep the seed's head/row/tile traversal. Both operands now have features
   on lanes, so a tile is assembled by reducing real products into its lanes. #}
{% macro step(reg, amount, tmp) %}
    {% if -128 <= amount <= 128 %}
    {% if amount > 0 %}INC {{ reg }} {{ amount }} ;;{% elif amount < 0 %}DEC {{ reg }} {{ -amount }} ;;{% endif %}
    {% else %}
    SET {{ tmp }} CR0 ;;
    {% for bit in range(32) %}
    {% if amount|abs // (2 ** (31-bit)) > 0 %}
    ADD {{ tmp }} {{ tmp }} {{ tmp }} ;;
    {% if (amount|abs // (2 ** (31-bit))) % 2 %}INC {{ tmp }} 1 ;;{% endif %}
    {% endif %}
    {% endfor %}
    {{ 'SUB' if amount < 0 else 'ADD' }} {{ reg }} {{ reg }} {{ tmp }} ;;
    {% endif %}
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
{% endmacro %}
{% set fast = k == 64 or k == 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.b }} ;;
    DEC LR4 1 ;;
plane:
    SET LR6 CR0 ;;
    {{ step('LR6', out0_d1, 'LR9') }}
head:
    SET LR7 LR1 ; SET LR8 {{ cr.m }} ;;
row:
{% if k == 64 %}
    {# First half is already aligned. The second uses a 64-lane cyclic
       window on both sides; stage just the query so its key stays in place. #}
    LD.MULT R0 LR7 {{ cr.in0 }} ; BEQ LR3 CR0 aligned ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    ADD LR11 LR4 CR1 ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.kword }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.kword }}.H {{ cr.qf_in0 }}.L {{ cr.out0 }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.out0 }} ;;
aligned:
    SET LR11 CR0 ; B tiles ;;
{% elif k == 128 %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR11 CR0 ;;
{% else %}
    {# For arbitrary head boundaries, zero the non-head lanes of each
       query chunk. A subset of a row is exact in its original format. #}
    SET LR9 LR7 ; SET LR10 {{ cr.kword }} ; SET LR11 CR0 ;;
    SET LR12 LR3 ; DEC LR11 1 ; SET LR13 CR0 ;;
    INC LR13 127 ;;
stage_chunk:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR14 CR0 ; SET LR15 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADDB LRD14 LR12 ;;
stage_lane:
    MULT.VE LR0 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD14 LRD14 7 ; DEC LR10 1 ; BEQ LR10 CR1 stage_last ;;
    BEQ LR12 LR13 stage_more ;;
    ADDBI LRD14 1 ; INC LR12 1 ; B stage_lane ;;
stage_more:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.query }} LR11 ; INC LR11 1 ; INC LR9 1 ; SET LR12 CR0 ; B stage_chunk ;;
stage_last:
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L {{ cr.query }} LR11 ; INC LR11 1 ;;
{% endif %}
tiles:
    SET LR9 LR2 ; SET LR15 {{ cr.n }} ;;
tile:
{% if n <= 128 %}
    SET LR14 LR15 ; SET LR12 CR0 ;;
{% else %}
    SET LR14 CR0 ; SET LR12 CR0 ;;
    INC LR14 128 ;;
    BGE.S LR15 LR14 tile_width ;;
    SET LR14 LR15 ;;
tile_width:
{% endif %}
    DEC LR14 3 ;;
{% macro dots(tag, first) %}
{{ tag }}:
    ADD LR10 LR9 LR12 ; SET LR13 CR0 ;
    {% if not fast %}LD.MULT R0 LR12 {{ cr.query }} ;{% endif %} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; DEC LR13 1 ;;
    BLT.S LR14 LR13 {{ tag }}_last ;;
    {% set ds = cr.kword ~ '.H' if k == 64 else cr.dsfull ~ '.L' %}
    {% set slot = 'LR3' if k == 64 else 'LR0' %}
    {% set agg = 'AGG.SUM.FIRST' if first else 'AGG.SUM' %}
{{ tag }}_more:
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; {{ agg }} LR13 {{ ds }} ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.brows }} ; INC LR13 1 ; BLT.S LR13 LR14 {{ tag }}_more ;;
{{ tag }}_last:
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; {{ agg }} LR13 {{ ds }} ; INC LR13 1 ;
    {% if not first %}INC LR12 1 ; BLT.S LR12 LR11 {{ tag }} ;{% endif %} ;;
{% endmacro %}
    {{ dots('first_chunk', true) }}
{% if not fast %}
    BEQ LR11 CR0 store_tile ;;
    INC LR12 1 ;;
    {{ dots('more_chunks', false) }}
    DEC LR12 1 ;;
{% endif %}
store_tile:
{% if n > 128 %}
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR15 LR14 last_tile ;;
    BEQ LR15 LR14 last_tile ;;
    {{ store('L') }}
    SUB LR9 LR10 LR12 ; DEC LR15 128 ;;
    ADD LR9 LR9 {{ cr.brows }} ; B tile ;;
last_tile:
{% endif %}
    {{ store('H') }}
    ADD LR7 LR7 {{ cr.arows }} ; DEC LR8 1 ; BLT.S CR1 LR8 row ;;
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    DEC LR6 1 ; BEQ LR6 CR1 next_plane ;;
    {{ step('LR3', k % 128, 'LR9') }}
    {{ step('LR1', k // 128, 'LR9') }}
    {{ step('LR2', k // 128, 'LR9') }}
{% if k % 128 %}
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BGE.S LR3 LR14 carry ;;
{% endif %}
    B head ;;
{% if k % 128 %}
carry:
    DEC LR3 128 ; INC LR1 1 ; INC LR2 1 ; B head ;;
{% endif %}
next_plane:
    {% set rewind = (out0_d1-1)*k//128 %}
    {{ step('LR1', (in0_d2+127)//128*in0_d1-rewind, 'LR9') }}
    {{ step('LR2', (in1_d2+127)//128*in1_d1-rewind, 'LR9') }}
    SET LR3 CR0 ; B plane ;;
done:
    HALT ;;
