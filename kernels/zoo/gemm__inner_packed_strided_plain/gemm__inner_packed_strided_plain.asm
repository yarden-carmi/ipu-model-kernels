{% if m > 1 and n == 128 and k == 128 and width == 128 and in0_d2 == 2 and in0_d3 == 64 and m % 128 == 0 %}
    SET LR0 CR0 ; SET LR9 {{ cr.minusone }} ; SET LR8 {{ cr.minusone }} ;;
    SET LR10 LR12 ; SET LR13 {{ cr.slot }} ;;
group:
    SET LR4 {{ cr.minusone }} ; SET LR6 LR15 ; INC LR9 1 ;;
    SUB LR5 LR9 LR12 ;;
col:
    SET LR2 LR8 ; SET LR7 {{ cr.minusone }} ; LD.MULT R1 LR4 {{ cr.w }} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.VE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
dot:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.lane_end }} dot ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.full }}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; ADD LR5 LR5 LR12 ; DEC LR6 1 ; BNE LR6 CR1 col ;;
    INC LR8 128 ; DEC LR10 1 ; BNE LR10 CR1 group ;;
    HALT ;;
{% elif m == 1 and k % in0_d3 == 0 and width == in0_d3 %}
    SET LR0 CR0 ; SET LR4 {{ cr.minusone }} ; SET LR5 {{ cr.minusone }} ;;
    SET LR6 LR10 ;;
fast_tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 {{ cr.minusone }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
    SET LR9 {{ cr.chunks }} ;;
fast_chunk:
    SET LR3 {{ cr.minusone }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
fast_lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.lane_end }} fast_lane ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; DEC LR9 1 ; BEQ LR9 CR1 fast_end_chunk ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; B fast_chunk ;;
fast_end_chunk:
    BEQ LR6 CR1 fast_tail ; DEC LR6 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B fast_tile ;;
fast_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    HALT ;;
{% else %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set reuse = chunks <= 4 %}
{% set slots = ['LR0', 'LR13', 'LR3', 'LR12'] %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR7 CR0 ;;
{% endmacro %}
{% macro mac(extra='', slot='LR0') %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR7 {{ f }} {{ extra }} ;;
{% endmacro %}
{% macro next_chunk(branch='') %}
    {{ mac('; LD.MULT R0 LR4 ' ~ cr.w ~ ' ; INC LR4 1') }}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 {{ cr.minusone }} ;;
    SET LR10 LR11 ;;
{% if reuse %}
    SET LR13 {{ cr.slot }} ;;
    ADD LR3 LR13 LR13 ;;
    ADD LR12 LR3 LR13 ;;
{% endif %}
batch:
    SET LR6 LR15 ; SET LR4 {{ cr.minusone }} ; SET LR7 CR0 ;;
channel:
    SET LR9 {{ cr.in0_d2 }} ; SET LR2 LR8 ;;
{% if reuse %}
    LD.MULT R1 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% for slot in slots[:chunks] %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1 ;;
{% endfor %}
{% endif %}
tile:
{% if reuse %}
    MULT.EE LR13 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% for slot in slots[:chunks-1] %}
    {{ mac('; LD.MULT R0 LR2 ' ~ cr.in0 ~ ' ; INC LR2 1', slot) }}
{% endfor %}
{% else %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR12 {{ cr.chunks }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; DEC LR12 1 ;;
{% if chunks <= 32 %}
{% for step in range(chunks - 1) %}
    {{ next_chunk() }}
{% endfor %}
{% else %}
full_chunk:
    {{ next_chunk('; DEC LR12 1 ; BNE LR12 CR1 full_chunk') }}
{% endif %}
{% endif %}
    {{ mac('; BEQ LR7 ' ~ cr.last ~ ' store_full', slots[chunks-1] if reuse else 'LR0') }}
    INC LR7 1 ; B advance ;;
store_full:
    {{ store(cr.full) }}
advance:
{% if reuse %}
    DEC LR9 1 ; BNE LR9 CR1 tile ;;
{% else %}
    DEC LR9 1 ; BEQ LR9 CR1 next_channel ;;
    SUB LR4 LR4 LR14 ; B tile ;;
{% endif %}
next_channel:
    DEC LR6 1 ; BNE LR6 CR1 channel ;;
{% if (out0_d1 * out0_d2) % 128 %}
    {{ store(cr.tail) }}
{% endif %}
    ADD LR8 LR8 LR1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
{% endif %}
