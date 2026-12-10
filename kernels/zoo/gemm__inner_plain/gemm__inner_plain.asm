{# A lane is (position, batch) within one output feature. Reduce each
   physical input row directly into that lane, without intermediate stores. #}
{% macro multiply(operand, acc, extra='') -%}
    {{ operand }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; {{ acc }} ; LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1{{ extra }} ;;
{%- endmacro %}
{% macro store(ds) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
    DEC LR1 1 ;;
{% endif %}
    SET LR3 {{ cr.n }} ; DEC LR2 1 ;;
feature:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
    DEC LR5 1 ; DEC LR4 1 ;;
{% endif %}
    SET LR7 {{ cr.tile_count }} ;;
tile:
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
    SET LR8 LR2 ; SET LR9 LR4 ;;
{% else %}
    SET LR8 LR2 ; SET LR9 CR0 ;;
{% endif %}
    INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ;;
{% for plane in range(2) %}
    {{ multiply('MULT.VE LR0 CR1', 'ACC.ADD.FIRST' if plane == 0 else 'ACC.ADD') }}
{% endfor %}
    SET LR10 LR8 ; SET LR14 CR0 ;;
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
    INC LR14 128 ; BNE LR7 CR1 dot_setup ;;
{% else %}
    INC LR14 127 ; BNE LR7 CR1 dot ;;
{% endif %}
    SET LR14 CR0 ;;
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
    INC LR14 {{ (m - 1) % 128 + 1 }} ;;
{% else %}
    INC LR14 {{ (m - 1) % 128 }} ;;
{% endif %}
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
dot_setup:
    DEC LR14 1 ; SET LR8 LR10 ; LD.MULT R0 LR10 {{ cr.w }} ;;
{% endif %}
dot:
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
{% for piece in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ;;
    {{ multiply('MULT.RC.VV LR0 R0', 'AGG.SUM LR9 ' ~ cr.valid ~ '.L', ' ; INC LR9 1' if loop.first else '') }}
{% if loop.last %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.valid }}.L ; LD.MULT R0 LR10 {{ cr.w }} ; SET LR8 LR10 ; BLT.S LR9 LR14 dot ;;
{% else %}
    {{ multiply('MULT.RC.VV LR0 R0', 'AGG.SUM LR9 ' ~ cr.valid ~ '.L') }}
{% endif %}
{% endfor %}
{% else %}
    SET LR8 LR10 ; SET LR11 LR5 ; SET LR12 {{ cr.pieces }} ; LD.MULT R0 LR8 {{ cr.w }} ;;
piece:
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; DEC LR12 1 ;;
{% for plane in range(2) %}
    {{ multiply('MULT.RC.VV LR0 R0', 'AGG.SUM LR9 ' ~ cr.valid ~ '.L', ' ; INC LR11 1 ; BNE LR12 CR0 piece' if loop.last else '') }}
{% endfor %}
    INC LR9 1 ; INC LR6 1 ; ADD LR5 LR5 {{ cr.batch_step }} ;;
    BNE LR6 {{ cr.out0_d0 }} lane_ready ;;
    ADD LR4 LR4 {{ cr.pieces }} ; SET LR6 CR0 ;;
    SET LR5 LR4 ;;
lane_ready:
    BLT.S LR9 LR14 dot ;;
{% endif %}
    DEC LR7 1 ;;
    BEQ LR7 CR0 last_tile ;;
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; B tile ;;
{% else %}
    {{ store(cr.full) }}
    INC LR1 1 ; B tile ;;
{% endif %}
last_tile:
{% if out0_d0 == 1 and (k + 127) // 128 <= 32 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR2 LR2 {{ cr.weight_step }} ; DEC LR3 1 ;;
{% else %}
    {{ store(cr.tail) }}
    INC LR1 1 ; ADD LR2 LR2 {{ cr.weight_step }} ; DEC LR3 1 ;;
{% endif %}
    BNE LR3 CR0 feature ;;
    HALT ;;
