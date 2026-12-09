{% set groups = (in0_d1 + 7) // 8 %}
{% set blocks = (out0_d3 + 7) // 8 %}
{% macro vec(idx='LR0', mask='LR0') %}MULT.RC.VE {{ idx }} CR1 0 {{ mask }} {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endmacro %}
{% macro store(base, ptr='LR0', ds=cr.full, qf=cr.qf_in0, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ qf }}.L {{ base }} {{ ptr }}{% endmacro %}
{% macro init(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for n in range(0, value | abs, 255) %}    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro seq(pair) %}SET LR{{ pair }} {{ cr.seq_lo }} ; SET LR{{ pair + 1 }} {{ cr.seq_hi }}{% endmacro %}
{% macro stride(pair) %}SET LR{{ pair }} {{ cr.stride_lo }} ; SET LR{{ pair + 1 }} {{ cr.stride_hi }}{% endmacro %}
{% macro reshape(src, dst, start=0) %}MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD{{ src }} LRD{{ dst }} {{ start }}{% endmacro %}
{% macro pack(count, last=false) %}
{% if count == 1 %}
    {{ stride(12) }} ; INC LR4 1 ;;
    {{ reshape(10, 12) }} ; INC LR3 1{% if not last %} ; LD.MULT R0 LR3 {{ cr.pooled }}{% endif %} ; {{ store(cr.tiles, 'LR4') }} ;;
{% else %}
{% for c in range(count) %}
    {{ reshape(10, 12) }}{% if not loop.first %} ; ADDBI LRD12 1{% else %} ; {{ stride(12) }}{% endif %} ; INC LR3 1{% if not loop.last or not last %} ; LD.MULT R0 LR3 {{ cr.pooled }}{% endif %}{% if loop.last %} ; INC LR4 1 ; {{ store(cr.tiles, 'LR4') }}{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}
{% macro unpack(count) %}
{% if groups == 1 %}
    {{ seq(10) }} ;;
{% for x in range(count) %}
    SET LR4 LR3 ; {{ seq(12) }} ; LD.MULT R0 LR4 {{ cr.tiles }} ;;
    {{ reshape(10, 12) }} ; INC LR2 1{% if x %} ; ADDBI LRD10 8{% endif %} ; {{ store(cr.out0, 'LR2', cr.valid, cr.qf_out0, act_out0 | default('identity')) }} ;;
{% endfor %}
{% else %}
    {{ seq(10) }} ; ADD LR4 LR3 CR1 ; LD.MULT R0 LR3 {{ cr.tiles }} ;;
{% for x in range(count) %}
{% for g in range(groups) %}
    {{ reshape(10, 12) }}{% if not loop.first %} ; ADDBI LRD12 8{% else %} ; {{ seq(12) }}{% if x %} ; ADDBI LRD10 8{% endif %}{% endif %}{% if not loop.last %}{% if not loop.first %} ; INC LR4 1{% endif %} ; LD.MULT R0 LR4 {{ cr.tiles }}{% else %} ; INC LR2 1 ; {{ store(cr.out0, 'LR2', cr.valid, cr.qf_out0, act_out0 | default('identity')) }}{% if x + 1 < count %} ; ADD LR4 LR3 CR1 ; LD.MULT R0 LR3 {{ cr.tiles }}{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
y:
    SET LR3 CR0 ; SET LR4 LR1 ; SET LR5 LR1 ;;
    SET LR6 LR1 ; SET LR12 CR1 ; DEC LR3 1 ;;
    {{ init('LR7', -1) }}
    {{ init('LR8', in0_d1 - 2) }}
    {{ init('LR9', (in0_d2 - 1) * in0_d1) }}
    {{ init('LR14', 1) }}
    BEQ LR1 LR0 top ;;
    DEC LR5 {{ in0_d1 }} ;;
top:
    BGE.S LR1 LR9 channel_init ;;
    INC LR6 {{ in0_d1 }} ;;
channel_init:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
channel:
    {# Duplicate the nearest valid row on a clipped vertical edge. #}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ; ADD LR5 LR5 LR14 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR6 {{ cr.in0 }} ; ADD LR4 LR4 LR14 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; {{ store(cr.window) }} ; ADD LR6 LR6 LR14 ;;
    LD.MULT.CYCLIC LR0 {{ cr.window }} LR0 ;;
    {{ vec('LR12', 'LR7') }} ; ACC.MAX.FIRST ;;
{% if in0_d3 % 2 and in0_d3 < 128 %}
    {# Replace the right shift's padded lane before including the other taps. #}
    SET LR11 {{ cr.edge_byte }} ; SET LR15 {{ cr.edge_byte }} ;;
    {{ vec() }} ; ACC.RESHAPE LRD10 LRD14 7 ;;
    SET LR14 CR1 ;;
{% endif %}
    {{ vec('LR7', 'LR12') }} ; ACC.MAX ;;
    {{ vec() }} ; ACC.MAX ; {{ store(cr.pooled, 'LR3') }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR3 1 ; BLT.S LR3 LR8 channel ;;

    {# Pack 8 channels x 8 columns into each scratch tile, column-major. #}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
    {{ init('LR6', blocks) }}
    {{ init('LR7', in0_d1 - in0_d1 % 8 - 1) }}
pack_block:
    {{ seq(10) }} ;;
    ADD LR10 LR10 LR10 ; ADD LR11 LR11 LR11 ;;
    SET LR3 CR0 ; ADDB LRD10 LR5 ; LD.MULT R0 LR3 {{ cr.pooled }} ;;
{% for group in range(in0_d1 // 8) %}
    {{ pack(8, loop.last and in0_d1 % 8 == 0) }}
{% endfor %}
{% if in0_d1 % 8 %}
    {{ pack(in0_d1 % 8, true) }}
{% endif %}
    INC LR5 16 ; DEC LR6 1 ;;
    BLT.S LR0 LR6 pack_block ;;

    {# Each multiply copies eight adjacent channels into the final row. #}
    SET LR3 CR0 ;;
{% if out0_d3 >= 8 %}
    {{ init('LR6', out0_d3 // 8) }}
unpack_block:
    {{ unpack(8) }}
    INC LR3 {{ groups }} ; DEC LR6 1 ;;
    BLT.S LR0 LR6 unpack_block ;;
{% endif %}
{% if out0_d3 % 8 %}
    {{ unpack(out0_d3 % 8) }}
{% endif %}
    {{ init('LR13', 2 * out0_d2 * in0_d1) }}
    INC LR1 {{ 2 * in0_d1 }} ;;
    BLT.S LR1 LR13 y ;;
    HALT ;;
