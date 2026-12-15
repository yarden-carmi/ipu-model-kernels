    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 LR14 ; SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ;;
{% for j in range((k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ [128, k - 128*j] | min - 2 }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; DEC LR3 1 ;;
lane_{{ j }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 1 ; BNE LR3 LR9 lane_{{ j }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.residual }} LR0 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% set seq_tiles = (out1_d2 + 127) // 128 %}
{% set qi = cr.qf_in1 ~ '.L' %}
{% set f = cr.full ~ '.L' %}
{% macro advance(reg, amount) %}
{% for block in range(amount // 128) %}
    INC {{ reg }} 128 ;;
{% endfor %}
{% if amount % 128 %}
    INC {{ reg }} {{ amount % 128 }} ;;
{% endif %}
{% endmacro %}
{% macro pair_pack(base, step, next0, next1, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 off on LR0{% if next0 %} ; INC LR2 {{ step }} ; LD.MULT R0 LR2 {{ base }}{% endif %} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 off on LR10 ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qi }} {{ cr.residual }} LR4{% if next1 %} ; INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }}{% endif %}{{ extra }} ;;
{% endmacro %}
{% macro packed_stage(s, tail=false, suffix='') %}
{% set base = cr.in1 if s == 0 else cr.residual %}
{% set step = in1_d1 if s == 0 else 1 %}
    SET LR2 {{ 'LR12' if s == 0 else 'CR1' }} ; SET LR11 CR0 ; SET LR4 CR0 ;;
{% if s % 2 == 1 %}
    INC LR4 128 ;;
{% elif s > 0 %}
    INC LR2 128 ;;
{% endif %}
{% if s == 6 %}
    SET LR4 LR6 ;;
{% endif %}
    SET LR5 LR4 ; INC LR11 {{ (61 if tail else 63) if s == 0 else 31 }} ; LD.MULT R0 LR2 {{ base }} ;;
    {{ advance('LR5', 32 * seq_tiles if s == 6 else 32) }}
{% if s == 6 %}
    SET LR3 LR4 ; SET LR9 LR5 ;;
    {{ advance('LR3', 63 * seq_tiles) }}
    {{ advance('LR9', 63 * seq_tiles) }}
{% endif %}
{% if s == 6 and tail %}
    SET LR7 LR1 ; INC LR1 31 ; SET LR8 CR0 ;;
    INC LR8 127 ;;
{% endif %}
    INC LR2 {{ step }} ; LD.MULT R1 LR2 {{ base }} ;;
{% set label = 'packed_' ~ s ~ suffix %}
{{ label }}:
{% if s == 0 %}
    {{ pair_pack(base, step, true, true, ' ; DEC LR11 1 ; BNE LR11 CR0 ' ~ label) }}
{% if tail %}
    {{ pair_pack(base, step, true, false) }}
    {{ pair_pack(base, step, false, false) }}
{% endif %}
{% else %}
{% for parity in range(2) %}
{% set h = 'on' if parity == 0 else 'on_inv' %}
{% set dst = 'LR4' if parity == 0 else 'LR5' %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ h }} off LR0{% if (not tail and parity == 0) or (tail and parity == 1) %} ; INC LR2 {{ step }}{% endif %}{% if not tail and parity == 1 %} ; LD.MULT R0 LR2 {{ base }}{% endif %} ;;
    MULT.VE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.STRIDE 64 {{ h }} off LR10
{% if s == 6 %}
{% if tail %}
{% set lane = 'LR7' if parity == 0 else 'LR1' %}
    ; LD.MULT R0 LR15 {{ cr.out0 }} ;;
    MULT.EE {{ lane }} CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; LD.MULT R0 LR0 {{ cr.residual }} ;;
    MULT.EE {{ lane }} CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; {{ 'DEC' if parity == 0 else 'INC' }} LR2 {{ step }} ; INC {{ 'LR3' if parity == 0 else 'LR9' }} {{ seq_tiles }} ; LD.MULT R0 LR2 {{ base }} ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} {{ dst }} ;;
{% else %}
    ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} {{ dst }}{% if parity == 1 %} ; INC LR2 {{ step }}{% endif %} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ f }} {{ cr.qf_out1 }}.L {{ cr.out1 }} {{ 'LR3' if parity == 0 else 'LR9' }} ; INC {{ dst }} {{ seq_tiles }}{% if not tail %} ; INC {{ 'LR3' if parity == 0 else 'LR9' }} {{ seq_tiles }}{% endif %}
{% if tail %}
{% if parity == 1 %}
    ; INC LR2 {{ step }} ; DEC LR11 1 ; LD.MULT R1 LR2 {{ base }} ; BNE LR11 CR0 {{ label }}
{% else %}
    ; INC LR7 1 ; INC LR1 1
{% endif %}
{% endif %}
{% else %}
    ; INC {{ dst }} 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qi }} {{ cr.residual }} {{ dst }}
{% endif %}
{% if not tail and parity == 1 %}
    {% if s != 6 %} ; INC LR2 {{ step }} ;{% else %};{% endif %} LD.MULT R1 LR2 {{ base }} ; DEC LR11 1 ; BNE LR11 CR0 {{ label }}
{% endif %}
    ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR15 LR5 ; SET LR12 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR1 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    SET LR8 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
    INC LR14 {{ in1_d1 - 1 }} ; INC LR8 {{ seq_tiles - 1 }} ;;
cache_chunk:
    BEQ LR8 CR0 cache_tail ; SET LR10 CR1 ;;
    INC LR10 1 ;;
{% for s in range(7) %}
    {{ packed_stage(s) }}
{% endfor %}
    {{ advance('LR12', 128 * in1_d1) }}
    INC LR6 1 ; DEC LR8 1 ; B cache_chunk ;;
cache_tail:
    INC LR10 1 ;;
{% for s in range(7) %}
    {{ packed_stage(s, s == 0 or s == 6, '_tail') }}
{% endfor %}
    INC LR1 1 ;;
    BEQ LR14 CR0 cache_end ; SET LR8 CR0 ;;
    {{ advance('LR6', 2 * out1_d3 * seq_tiles - (seq_tiles - 1)) }}
    {% for i in range((seq_tiles - 1) * in1_d1) %}
    DEC LR12 128 ;;
    {% endfor %}
    INC LR12 1 ; INC LR8 {{ seq_tiles - 1 }} ; DEC LR14 1 ; B cache_chunk ;;
cache_end:
    HALT ;;
