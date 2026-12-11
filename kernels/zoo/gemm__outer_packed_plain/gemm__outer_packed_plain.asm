{% macro step(ptr, lane, branch=false) %}
    LD.MULT R0 {{ ptr }} {{ cr.in0 }} ;;
    {% for digit in range(2) %}
    MULT.RC.VE LR0 {{ lane }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if branch and loop.last %} ; DEC LR10 1 ; BNE LR10 CR1 pair{% endif %}{% if loop.last %} ; ADD {{ ptr }} {{ ptr }} {{ cr.pitch }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR15 {{ cr.batches }} ; DEC LR5 1 ;;
batch:
    SET LR14 {{ cr.rows }} ; SET LR11 CR0 ; SET LR12 {{ cr.secondlane }} ;;
    SET LR8 LR6 ; ADD LR13 LR6 LR1 ;;
row:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    SET LR2 LR8 ; SET LR3 LR13 ;;
    {% for digit in range(2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {% endfor %}
{% if k >= 2 %}
    SET LR10 {{ cr.pairs }} ;;
pair:
    {{ step('LR2', 'LR11') }}
    {{ step('LR3', 'LR12', true) }}
{% endif %}
{% if k % 2 %}
    {{ step('LR2', 'LR11') }}
{% endif %}
    DEC LR4 1 ; DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR14 1 ; BEQ LR14 CR1 next_batch ;;
    INC LR11 1 ; INC LR12 1 ;;
    BLT.S LR11 LR7 no_first_wrap ;;
    SET LR11 CR0 ; INC LR8 1 ;;
no_first_wrap:
    BLT.S LR12 LR7 row ;;
    SET LR12 CR0 ; INC LR13 1 ; B row ;;
next_batch:
    ADD LR6 LR6 {{ cr.batchstep }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
