{# Keep the seed's three weight digits, but reduce along K and place the
   scalar dots directly in the consumer's spatial lanes. #}
{% set f = cr.dot_ds ~ '.L' %}
{% set kt = cr.dot_ds ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro zero() %}
    MULT.EE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
{% endmacro %}
{% macro constant(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endif %}
{% if (value // (2 ** bit)) % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro digit(ds, next_load=true, extra='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; AGG.SUM LR7 {{ ds }}{% if next_load %} ; LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; INC LR9 1{% endif %}{{ extra }} ;;
{% endmacro %}
{% macro chunk(ds, extra='', ready=false, prefetch=false, first=false) %}
{% if not ready %}
    LD.MULT R0 LR8 {{ cr.in0 }}{% if not first %} ; INC LR8 1{% endif %} ;;
{% endif %}
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0{% if not first %} ; INC LR9 1{% endif %} ;;
    {{ digit(ds) }}
    {{ digit(ds) }}
    {{ digit(ds, false, (' ; LD.MULT R0 LR8 ' ~ cr.in0 ~ ' ; INC LR8 1' if prefetch else '') ~ extra) }}
{% endmacro %}
{% macro normalize(label, a, w) %}
{{ label }}:
    BLT.S {{ w }} {{ cr.weight_rows }} {{ label }}_done ;;
    SUB {{ w }} {{ w }} {{ cr.weight_rows }} ;;
    ADD {{ a }} {{ a }} {{ cr.input_pitch }} ; B {{ label }} ;;
{{ label }}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
    {{ constant('LR13', out0_d0 * out0_d1) }}
    {{ constant('LR14', 127) }}
head:
    SET LR4 LR3 ; SET LR15 LR2 ;;
    {{ constant('LR12', out0_d3) }}
plane:
    SET LR5 LR15 ; SET LR6 LR4 ;;
    SET LR11 {{ cr.spatial }} ;;
tile:
    {{ zero() }}
lane:
    SET LR8 LR5 ; SET LR9 LR6 ;;
{% set advance = ' ; DEC LR11 1 ; ADD LR6 LR6 ' ~ cr.lane_step ~ ' ; BEQ LR11 CR1 last_tile' %}
{% if k <= 4 * 128 %}
{% for c in range((k + 127) // 128) %}
    {{ chunk(kt if loop.last else f, advance if loop.last and not bias else '', ready=not loop.first, prefetch=not loop.last, first=loop.first) }}
{% endfor %}
{% else %}
    DEC LR8 1 ; DEC LR9 1 ;;
    {{ constant('LR10', (k - 1) // 128) }}
dot_chunk:
    DEC LR10 1 ;;
    {{ chunk(f, ' ; BNE LR10 CR0 dot_chunk') }}
    {{ chunk(kt, advance if not bias else '') }}
{% endif %}
{% if bias %}
    LD.MULT R0 LR9 {{ cr.w }} ; INC LR9 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR7 {{ f }}{{ advance }} ;;
{% endif %}
{% if out0_d3 <= n %}
    BLT.S LR6 {{ cr.weight_rows }} lane_ready ;;
    SUB LR6 LR6 {{ cr.weight_rows }} ; ADD LR5 LR5 {{ cr.input_pitch }} ;;
lane_ready:
{% else %}
    {{ normalize('lane_wrap', 'LR5', 'LR6') }}
{% endif %}
    BEQ LR7 LR14 full_tile ;;
    INC LR7 1 ; B lane ;;
full_tile:
    INC LR1 1 ; ACTIVATE.QUANTIZE {{ act }} {{ f }} {{ qo }} {{ cr.out0 }} LR1 ; B tile ;;
last_tile:
    INC LR1 1 ; ACTIVATE.QUANTIZE {{ act }} {{ cr.out_ds }}.L {{ qo }} {{ cr.out0 }} LR1 ;;
    {{ zero() }}
    INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.out_ds }}.H {{ qo }} {{ cr.out0 }} LR1 ;;
    DEC LR12 1 ; BEQ LR12 CR1 next_head ;;
    ADD LR4 LR4 {{ cr.weight_pitch }} ;;
    {{ normalize('plane_wrap', 'LR15', 'LR4') }}
    B plane ;;
next_head:
    DEC LR13 1 ; BEQ LR13 CR1 finish ;;
    ADD LR2 LR2 {{ cr.head_input_step }} ; ADD LR3 LR3 {{ cr.head_weight_step }} ;;
    {{ normalize('head_wrap', 'LR2', 'LR3') }}
    B head ;;
finish:
    HALT ;;
