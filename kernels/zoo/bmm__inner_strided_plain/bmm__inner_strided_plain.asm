{# The transposed left view has each reduction row in its own stored row.
   The packed right operand supplies a scalar for each column. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.groups }} ;;
group:
    SET LR4 CR0 ; SET LR5 {{ cr.n }} ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
column:
    SET LR8 CR0 ; SET LR9 {{ cr.ntiles }} ;;
tile:
    ADD LR10 LR0 LR8 ; ADD LR11 LR1 LR6 ; SET LR12 LR7 ;;
    SET LR14 CR0 ;;
    SET LR13 {{ cr.k }} ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ;;
    {% if k <= 32 %}
    {% for i in range(k) %}
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} {% if i > 0 %}; INC LR12 1 {% endif %}{% if i + 1 < k %}; ADD LR10 LR10 {{ lr.astep }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 {% endif %};;
    {% endfor %}
    {% else %}
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR13 1 ;;
    BEQ LR13 CR0 store ;;
reduce:
    ADD LR10 LR10 {{ lr.astep }} ; INC LR12 1 ;;
    {% if k > 128 %}
    BLT.S LR12 {{ cr.lanes }} no_wrap ;;
    SET LR12 CR0 ; INC LR11 1 ;;
no_wrap:
    {% endif %}
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ;;
    MULT.RC.VE LR14 LR12 0 LR14 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR13 1 ; BNE LR13 CR1 reduce ;;
    {% endif %}
store:
    BEQ LR9 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B stored ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
    INC LR2 1 ; INC LR8 1 ; DEC LR9 1 ; BNE LR9 CR1 tile ;;
    {% if k <= 128 %}
    INC LR4 1 ; INC LR7 {{ k }} ;;
    {% if 128 // k > 1 %}
    {% if k * (128 // k) < 128 %}
    {# slot count is checked against a compile-time value held in LR14. #}
    {% endif %}
    {% endif %}
    {% if 128 // k == 1 %}
    SET LR7 CR0 ; INC LR6 1 ;;
    {% else %}
    SET LR14 CR0 ;;
    INC LR14 {{ 128 // k }} ;;
    BLT.S LR4 LR14 next_column ;;
    SET LR4 CR0 ; SET LR7 CR0 ; INC LR6 1 ;;
next_column:
    {% endif %}
    {% else %}
    ADD LR6 LR6 {{ cr.bstep }} ;;
    {% endif %}
    DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR0 LR0 {{ cr.abatch }} ; ADD LR1 LR1 {{ cr.bbatch }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
