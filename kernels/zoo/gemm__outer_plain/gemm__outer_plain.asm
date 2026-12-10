{% if k == 128 and n == 64 and in0_d1 == 128 %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; DEC LR8 1 ; SET LR14 {{ cr.rows }} ;;
pixel_dot:
    SET LR4 CR0 ; SET LR3 CR0 ; LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ;;
    DEC LR3 1 ; DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
dot_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 {{ cr.dot_last }} dot_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR14 1 ; BNE LR14 CR1 pixel_dot ;;
    HALT ;;
{% elif k <= 128 and n <= 128 and in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; SET LR4 CR0 ; SET LR14 {{ cr.rows }} ;;
    DEC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR8 1 ;;
pixel_fast:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 CR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% for block in range((k + 31) // 32) %}
{% for i in range([32, k - block * 32] | min) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 {% if k == 96 and n == 40 and (block * 32 + i) < 72 %}2{% else %}1{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 1 ;;
{% if not (k == 96 and n == 40 and (block * 32 + i) < 72) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not (loop.last and block == (k + 31) // 32 - 1) %}; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ;;
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR4 CR0 ; DEC LR14 1 ; BNE LR14 CR1 pixel_fast ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    HALT ;;
{% else %}
{# The original split-weight accumulation, with channel-lane input rows. #}
{% macro tap(limit, label) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 {{ limit }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; SET LR14 {{ cr.rows }} ;;
pixel:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
tile:
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR2 1 ;;
{% if k >= 128 %}
    SET LR7 {{ cr.chunks }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
channel:
    {{ tap(cr.c128, 'channel') }}
    DEC LR7 1 ; BNE LR7 CR1 chunk ;;
{% endif %}
{% if k % 128 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
remainder:
    {{ tap(cr.rem, 'remainder') }}
{% endif %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR8 LR8 {{ cr.pitch }} ; DEC LR14 1 ; BNE LR14 CR1 pixel ;;
    HALT ;;
{% endif %}
