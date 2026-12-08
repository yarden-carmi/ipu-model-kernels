{% set packed = in0_d3 <= 64 %}
{% set compact = in0_d3 % 32 == 24 and packed %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.poolds ~ '.L' %}
{% macro mult(slot='LR0', cyclic=false, scalar='CR1') -%}
MULT.{{ 'RC.' if cyclic else '' }}VE {{ slot }} {{ scalar }} 0 LR0 {{ ds }} {{ q }}
{%- endmacro %}
{% macro seq(pair) -%}
SET LR{{ pair }} {{ cr.seqlo }} ; SET LR{{ pair+1 }} {{ cr.seqhi }}
{%- endmacro %}
{% macro save(tensor, ptr, spec=ds) -%}
ACTIVATE.QUANTIZE identity {{ spec }} {{ q }} {{ tensor }} {{ ptr }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
pool_row:
    SET LR1 LR11 ; SET LR3 CR0 ; SET LR4 CR1 ;;
    SET LR5 CR0 ; SET LR14 CR1 ; SET LR15 CR0 ;;
{% if compact %}
    INC LR5 126 ; INC LR14 126 ; INC LR15 {{ in0_d3 // 2 + 1 }} ;;
    SET LR2 CR0 ; SET LR10 CR0 ;;
    INC LR2 2 ; INC LR10 128 ;;
{% else %}
    INC LR5 128 ; INC LR14 128 ; INC LR15 {{ in0_d3 }} ;;
{% endif %}
pool_channel:
{% if compact %}
{# Two leading lanes become one after decimation. This puts both packed
   halves at legal cyclic windows (e.g. lanes 1 and 29 for width 56). #}
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR10 ;;
    MULT.RC.VE LR5 {{ cr.up }} 0 LR2 {{ ds }} {{ q }} ; ACC.MAX.FIRST ;;
    MULT.RC.VE LR14 {{ cr.up }} 0 LR2 {{ ds }} {{ q }} ; ACC.MAX ; {{ save(cr.temp, 'LR0') }} ;;
    LD.MULT R0 LR0 {{ cr.temp }} ; INC LR1 1 ;;
    {{ mult() }} ; ACC.STRIDE 64 on off LR0 ; {{ save(cr.temp, 'LR0') }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.temp }} LR0 ;;
    {{ mult('LR4', true) }} ; ACC.MAX.FIRST ;;
    {{ mult('LR15', true) }} ; ACC.MAX ; {{ save(cr.pooled, 'LR3', cr.poolds ~ '.H') }} ;;
{% else %}
{% if packed %}
{# Other packed widths need an explicit alignment of the bottom row. #}
    LD.MULT R0 LR1 {{ cr.in0 }} ; {{ seq(6) }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; {{ seq(8) }} ; ADDB LRD6 LR15 ;;
    {% for part in range((in0_d3 + 7) // 8) %}
    {{ mult(scalar=cr.up) }} ; ACC.RESHAPE LRD6 LRD8 0 {% if loop.last %}; {{ save(cr.temp, 'LR0', cr.outds ~ '.H') }}{% endif %}{% if not loop.first %}; ADDBI LRD6 8 ; ADDBI LRD8 8{% endif %} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR0 {{ cr.temp }} LR5 ;;
{% else %}
    ADD LR10 LR1 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR5 ;;
{% endif %}
    {{ mult('LR0', true, cr.up) }} ; ACC.MAX.FIRST ;;
    {{ mult('LR4', true, cr.up) }} ; ACC.MAX ;;
    {{ mult('LR5', true, 'CR1' if packed else cr.up) }} ; ACC.MAX ;;
    {{ mult('LR14', true, 'CR1' if packed else cr.up) }} ; ACC.MAX ; {{ save(cr.temp, 'LR0', cr.outds ~ '.H') }} ;;
    LD.MULT R0 LR0 {{ cr.temp }} ; INC LR1 {{ 1 if packed else 2 }} ;;
    {{ mult() }} ; ACC.STRIDE 64 on off LR0 ; {{ save(cr.pooled, 'LR3', cr.poolds ~ '.H') }} ;;
{% endif %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.pitch_y }}.H pool_channel ;;
    SET LR11 LR1 ;;
    {% if out0_d2 % 8 %}
    {{ mult(scalar='CR0') }} ; ACC.ADD.FIRST ; {{ save(cr.pooled,'LR3') }} ;;
    {% for p in range(7 - out0_d2 % 8) %}
    INC LR3 1 ; {{ save(cr.pooled,'LR3') }} ;;
    {% endfor %}
    {% endif %}

{# Transpose within a channel: each scratch tile contains eight y rows
   interleaved at eight x positions. #}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; INC LR10 {{ ((out0_d3 + 7) // 8) * 8 }} ;;
    {{ seq(14) }} ;;
    {% for bit in range(3) %}
    ADD LR14 LR14 LR14 ; ADD LR15 LR15 LR15 ;;
    {% endfor %}
interleave_x:
    SET LR1 CR0 ; {{ seq(6) }} ;;
    SET LR5 CR0 ; ADDB LRD6 LR3 ;;
interleave_group:
    SET LR8 LR14 ; SET LR9 LR15 ; LD.MULT R0 LR1 {{ cr.pooled }} ;;
    {% macro interleave(first, last) %}
    {{ mult() }} ; ACC.RESHAPE LRD6 LRD8 0 {% if not last %}; LD.MULT R0 LR1 {{ cr.pooled }} ; INC LR1 1{% else %}; INC LR1 1 ; INC LR2 1 ; {{ save(cr.tiles,'LR2') }}{% endif %}{% if not first %}; ADDBI LRD8 1{% endif %} ;;
    {% endmacro %}
    {% for c in range(8) %}{{ interleave(loop.first, loop.last) }}{% endfor %}
    INC LR5 8 ;;
    BLT.S LR5 LR13 interleave_group ;;
    INC LR3 8 ;;
    BLT.S LR3 LR10 interleave_x ;;

    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ out0_d3 }} ; DEC LR12 1 ; SET LR4 CR0 ;;
    INC LR4 64 ; SET LR14 LR13 ;;
    DEC LR14 16 ;;
emit_pixel:
    SET LR1 LR2 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{ cr.tiles }} ;;
    {{ seq(6) }} ;;
    {{ seq(8) }} ; ADDB LRD6 LR3 ;;
    {% if out0_d2 > 8 %}
    {{ mult(scalar=cr.down) }} ; ACC.RESHAPE LRD6 LRD8 0 ; LD.MULT R0 LR1 {{ cr.tiles }} ; INC LR1 1 ; INC LR5 8 ;;
    {% if out0_d2 > 16 %}
emit_group:
    {# Load ahead while scattering the previously loaded tile. #}
    {{ mult(scalar=cr.down) }} ; ACC.RESHAPE LRD6 LRD8 0 ; LD.MULT R0 LR1 {{ cr.tiles }} ; ADDBI LRD8 8 ; INC LR5 8 ; INC LR1 1 ; BLT.S LR5 LR14 emit_group ;;
    {% endif %}
    {% endif %}
    {{ mult(scalar=cr.down) }} ; ACC.RESHAPE LRD6 LRD8 0 ; INC LR1 1 {% if out0_d2 > 8 %}; ADDBI LRD8 8{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; INC LR3 8 ; DEC LR10 1 ;;
    BZ LR10 row_done ;;
    BLT.S LR3 LR4 emit_pixel ;;
    SET LR3 CR0 ; SET LR2 LR1 ; B emit_pixel ;;
row_done:
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.pitch_y }}.L pool_row ;;
    HALT ;;
