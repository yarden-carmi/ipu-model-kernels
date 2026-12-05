{% set groups = (in0_d1 + 7) // 8 %}
{% set blocks = (out0_d3 + 7) // 8 %}
{% macro vec(idx='LR0', mask='LR0') %}MULT.RC.VE {{ idx }} CR1 0 {{ mask }} {{ cr.full }}.L {{ cr.qf_in0 }}.L{% endmacro %}
{% macro store(base, ptr='LR0', ds=cr.full, qf=cr.qf_in0, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ qf }}.L {{ base }} {{ ptr }}{% endmacro %}
{% macro init(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if value %}    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ value | abs }} ;;
{% endif %}
{% endmacro %}
{% macro seq(pair) %}SET LR{{ pair }} {{ cr.seq_lo }} ; SET LR{{ pair + 1 }} {{ cr.seq_hi }}{% endmacro %}
{% macro stride(pair) %}SET LR{{ pair }} {{ cr.stride_lo }} ; SET LR{{ pair + 1 }} {{ cr.stride_hi }}{% endmacro %}
{% macro reshape(src, dst, start=0) %}MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD{{ src }} LRD{{ dst }} {{ start }}{% endmacro %}
{% macro pack(count) %}
    {{ stride(12) }} ; LD.MULT R0 LR3 {{ cr.pooled }} ;;
{% for c in range(count) %}
    {{ reshape(10, 12) }}{% if not loop.first %} ; ADDBI LRD12 1{% endif %} ; INC LR3 1{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.pooled }}{% endif %} ;;
{% endfor %}
    {{ store(cr.tiles, 'LR4') }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
y:
    SET LR3 CR0 ; SET LR4 LR1 ; SET LR6 CR1 ;;
    {{ init('LR7', -1) }}
    {{ init('LR8', in0_d1) }}
    {{ init('LR9', in0_d2 - 1) }}
    {{ init('LR14', in0_d2) }}
channel:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR5 LR4 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; DEC LR5 1 ; BEQ LR1 LR0 top ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
top:
    INC LR5 2 ; BGE.S LR1 LR9 bottom ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
bottom:
    {{ store(cr.window) }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.window }} LR0 ;;
    {{ vec('LR6', 'LR7') }} ; ACC.MAX.FIRST ;;
{% if in0_d3 % 2 and in0_d3 < 128 %}
    {# Replace the right shift's padded lane before including the other taps. #}
    SET LR11 {{ cr.edge_byte }} ; SET LR15 {{ cr.edge_byte }} ;;
    {{ vec() }} ; ACC.RESHAPE LRD10 LRD14 7 ;;
    SET LR14 CR0 ; INC LR14 {{ in0_d2 }} ;;
{% endif %}
    {{ vec('LR7', 'LR6') }} ; ACC.MAX ;;
    {{ vec() }} ; ACC.MAX ; {{ store(cr.window) }} ; ADD LR4 LR4 LR14 ;;
    LD.MULT.CYCLIC LR0 {{ cr.window }} LR0 ;;
    {{ vec() }} ; ACC.STRIDE 64 on off LR0 ; {{ store(cr.pooled, 'LR3') }} ;;
    INC LR3 1 ;;
    BLT.S LR3 LR8 channel ;;

    {# Pack 8 channels x 8 columns into each scratch tile, column-major. #}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {{ init('LR6', blocks) }}
    {{ init('LR7', in0_d1 - in0_d1 % 8) }}
pack_block:
    {{ seq(10) }} ;;
    SET LR3 CR0 ; ADDB LRD10 LR5 ;;
{% if in0_d1 >= 8 %}
pack_group:
    {{ pack(8) }}
    INC LR4 1 ; BLT.S LR3 LR7 pack_group ;;
{% endif %}
{% if in0_d1 % 8 %}
    {{ pack(in0_d1 % 8) }}
    INC LR4 1 ;;
{% endif %}
    INC LR5 8 ; DEC LR6 1 ;;
    BLT.S LR0 LR6 pack_block ;;

    {# Each multiply copies eight adjacent channels into the final row. #}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    {{ init('LR7', out0_d3) }}
    {{ init('LR9', 64) }}
unpack_x:
    SET LR4 LR3 ; {{ seq(12) }} ;;
    {{ seq(10) }} ;;
    LD.MULT R0 LR4 {{ cr.tiles }} ; ADDB LRD10 LR5 ;;
{% for g in range(groups) %}
    {{ reshape(10, 12) }}{% if not loop.first %} ; ADDBI LRD12 8{% endif %}{% if not loop.last %} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.tiles }}{% else %} ; {{ store(cr.out0, 'LR2', cr.valid, cr.qf_out0, act_out0 | default('identity')) }} ; INC LR6 1 ; INC LR5 8{% endif %} ;;
{% endfor %}
    INC LR2 1 ;;
    BGE.S LR6 LR7 next_y ;;
    BLT.S LR5 LR9 unpack_x ;;
    SET LR5 CR0 ; INC LR3 {{ groups }} ; BEQ LR0 LR0 unpack_x ;;
next_y:
    {{ init('LR13', 2 * out0_d2) }}
    INC LR1 2 ;;
    BLT.S LR1 LR13 y ;;
    HALT ;;
