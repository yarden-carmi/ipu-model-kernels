{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set chunks = (s0_k + 127) // 128 %}
{% set batch = in1_d1 * in1_d2 %}
{% set aligned = batch % 128 == 0 %}
{% set step = s0_m % 128 %}
{% macro integer(reg, value) %}
{% for bit in range(value.bit_length()-1, -1, -1) %}
{% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // (2**bit)) % 2 %}INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro mac(next='', branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR3 1 {{ next }} {{ branch }} ;;
{% endmacro %}
{% macro chunk(count, label, more) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ; SET LR7 CR0 ;;
{% if count > 1 %}
    DEC LR3 1 {% if count > 3 %}; INC LR7 {{ count - 3 }}{% elif count == 2 %}; DEC LR7 1{% endif %} ;;
{{ label }}:
    {{ mac(' ; LD.MULT.CYCLIC LR4 ' ~ cr.w ~ ' LR0 ; INC LR4 1', ' ; BLT.S LR3 LR7 ' ~ label) }}
{% endif %}
{% if count == 1 %}
    DEC LR3 1 ;;
{% endif %}
    {{ mac(' ; LD.MULT.CYCLIC LR4 ' ~ cr.w ~ ' LR0 ; INC LR4 1' if more else '') }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 {{ cr.s0_m }} ; DEC LR1 1 ; DEC LR5 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
{% if not aligned %}
    SET LR12 CR0 ; SET LR15 CR0 ;;
    {{ integer('LR12', batch) }}
    {{ integer('LR15', (batch+127)//128) }}
{% endif %}
row:
    SET LR4 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR14 LR10 ; SET LR13 LR11 ; SET LR3 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; DEC LR3 1 ;;
    SET LR7 CR0 ;;
{% if s0_n % 128 %}
    BEQ LR9 CR1 res_tail ;;
    INC LR7 127 ; B {{ 'res_start' if aligned and not step else 'res_lane' }} ;;
res_tail:
{% if s0_n % 128 > 1 %}INC LR7 {{ s0_n % 128 - 1 }} ;;{% endif %}
{% else %}
    INC LR7 127 ;;
{% endif %}
{% if aligned and not step %}
res_start:
    LD.MULT R0 LR13 {{ cr.in1 }} ; SET LR2 LR7 ; BEQ LR7 CR0 res_drain ;;
    DEC LR2 2 ;;
res_pipeline:
    MULT.EE LR14 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; INC LR3 1 ; ADD LR13 LR13 {{ cr.res_step }} ; LD.MULT R0 LR13 {{ cr.in1 }} ; BLT.S LR3 LR2 res_pipeline ;;
res_drain:
    MULT.EE LR14 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; INC LR3 1 ;;
{% else %}
res_lane:
{% if not aligned %}
    SET LR2 LR14 ; SET LR13 CR0 ;;
res_batch:
    BLT.S LR2 LR12 res_div ;;
    SUB LR2 LR2 LR12 ; ADD LR13 LR13 LR15 ; B res_batch ;;
res_div:
    BLT.S LR2 LR6 res_load ;;
    DEC LR2 128 ; INC LR13 1 ; B res_div ;;
res_load:
{% endif %}
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
    MULT.EE {{ 'LR14' if aligned else 'LR2' }} CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.one }}.L ; INC LR3 1 ;;
    BEQ LR3 LR7 res_end ;;
{% if aligned %}
    ADD LR13 LR13 {{ cr.res_step }} {% if step %}; INC LR14 {{ step }}{% endif %} ;;
{% if step %}
    BLT.S LR14 LR6 res_lane ;;
    DEC LR14 128 ; INC LR13 1 ;;
{% endif %}
{% else %}
    ADD LR14 LR14 {{ cr.s0_m }} ;;
{% endif %}
    B res_lane ;;
res_end:
{% endif %}
{% if not aligned %}
    ADD LR10 LR14 {{ cr.s0_m }} ;;
{% else %}
    ADD LR11 LR13 {{ cr.res_step }} {% if step %}; INC LR14 {{ step }}{% endif %} ;;
{% if step %}
    BLT.S LR14 LR6 res_next_tile ;;
    DEC LR14 128 ; INC LR11 1 ;;
res_next_tile:
{% endif %}
    SET LR10 LR14 ;;
{% endif %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR2 LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% for c in range(chunks) %}
    {{ chunk([128, s0_k - 128*c] | min, 'lane_' ~ c, not loop.last) }}
{% endfor %}
    INC LR5 1 ; DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR8 1 ; BEQ LR8 CR1 done ;;
    SET LR10 {{ cr.s0_m }} ; SET LR11 CR0 ;;
    SUB LR10 LR10 LR8 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    {{ integer('LR2', in0_d1) }}
res_position:
    BLT.S LR10 LR2 res_position_done ;;
    SUB LR10 LR10 LR2 ; INC LR3 1 ; B res_position ;;
res_position_done:
    SET LR2 LR10 ; SET LR10 LR3 ;;
    SET LR7 CR0 ;;
    {{ integer('LR7', in0_d0) }}
res_position_mul:
    ADD LR10 LR10 LR2 ; DEC LR7 1 ; BNE LR7 CR1 res_position_mul ;;
{% if aligned %}
row_div:
    BLT.S LR10 LR6 row ;;
    DEC LR10 128 ; INC LR11 1 ; B row_div ;;
{% else %}
    B row ;;
{% endif %}
done:
    HALT ;;
