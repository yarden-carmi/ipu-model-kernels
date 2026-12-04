{% macro affine(next, update, branch, first=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; {% if update %}{{ update }} ; {% endif %}{% if first %}LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; {% endif %};;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; {% if first %}LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; {% endif %};;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; {% if first %}LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ; {% endif %};;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c3 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next %}LD.MULT R0 LR11 {{ cr.in0 }} ; {% endif %}{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR4 CR0 ; SET LR3 LR2 ;;
    INC LR3 128 ; INC LR4 4 ;;
batch:
    SET LR6 CR0 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BNE LR4 {{ cr.blocks }} generic ;;
    {% for i in range(3) %}
    {{ affine(true, '', '', i == 0) }}
    {% endfor %}
tail:
    {{ affine(false, 'INC LR6 1', 'BLT.S LR6 ' ~ cr.channels ~ ' channel') }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.batches }} batch ;;
    HALT ;;
generic:
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; DEC LR9 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ; BEQ LR9 CR0 tail ;;
row:
    {{ affine(true, 'DEC LR9 1', 'BLT.S CR0 LR9 row') }}
    BEQ CR0 CR0 tail ;;
