{% macro loadcoef() %}LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1{% endmacro %}
{% macro loadinput() %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }}{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; DEC LR10 1{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR7 {{ cr.width }} ; DEC LR3 1 ;;
column:
    SET LR5 CR0 ; SET LR9 {{ cr.n }} ;;
channel:
    // Tiles are contiguous within each channel; successive inputs are one tile group apart.
    SET LR10 {{ cr.tiles }} ; SET LR11 LR6 ;;
tile:
    SET LR8 LR5 ; SET LR2 LR11 ; SET LR4 {{ cr.k }} ;;
    DEC LR8 1 ; SUB LR2 LR2 {{ cr.tiles }} ;;
    {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ loadcoef() }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadinput() }} ;;
    {{ loadcoef() }} ;;
{% if k <= 32 %}
{% for i in range(k) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not loop.last %}; {{ loadinput() }}{% endif %} ;;
{% if not loop.last %}    {{ loadcoef() }} ;;
{% endif %}
{% endfor %}
{% else %}
reduce:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ loadcoef() }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR4 1 ;;
    BEQ LR4 CR0 finish ;;
    {{ loadinput() }} ;;
    {{ loadcoef() }} ; B reduce ;;
finish:
{% endif %}
    BEQ LR10 CR1 tail ;;
    {{ store(cr.full) }} ; INC LR11 1 ; B tile ;;
tail:
    {{ store(cr.ds) }} ; DEC LR9 1 ;;
    SET LR5 LR8 ;;
    INC LR5 1 ; BNE LR9 CR0 channel ;;
    ADD LR6 LR11 {{ cr.column_step }} ; DEC LR7 1 ;;
    BNE LR7 CR0 column ;;
    HALT ;;
