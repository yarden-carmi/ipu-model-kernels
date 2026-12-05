{% macro coef() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0{% endmacro %}
{% macro mac() %}INC LR7 1 ; MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro store(ds) %}INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endmacro %}
{% if m == 1 and k > 32 and k <= 128 and n > 1 and n <= 128 %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{ cr.n }} ; DEC LR5 1 ; DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; DEC LR6 2 ;;
dot:
{% if k == 96 and n == 24 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; BLT.S LR5 LR6 dot ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ;;
{% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; BLT.S LR5 LR6 dot ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.coeff }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 {{ cr.start }} ; SET LR3 {{ cr.m }} ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR9 128 ; INC LR10 125 ; DEC LR11 1 ;;
    SET LR2 LR11 ; SET LR12 {{ cr.final_limit }} ; SET LR13 CR0 ;;
    INC LR13 127 ;;
row:
    SET LR4 LR11 ; SET LR5 {{ cr.ochunks }} ;;
tile:
    {{ coef() }} ; SET LR6 LR1 ; SET LR8 {{ cr.k }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ coef() }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ;;
{% if k <= 32 %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR7 CR0 ;;
{% for i in range(k) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD {% if not loop.last %}; {{ coef() }}{% endif %} ;;
{% if not loop.last %}    INC LR7 1 ;;
{% endif %}
{% endfor %}
{% else %}
panel:
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR7 LR11 ; BLT.S LR9 LR8 full_panel ;;
    B final_panel ;;
full_panel:
    {{ mac() }} ; {{ coef() }} ; BLT.S LR7 LR10 full_panel ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ; INC LR6 1 ; DEC LR8 128 ; B panel ;;
{% if (k - 1) % 128 + 1 > 1 %}
final_panel:
    {{ mac() }} ; {{ coef() }} ; BLT.S LR7 LR12 final_panel ;;
{% else %}
final_panel:
{% endif %}
    {{ mac() }} ;;
{% endif %}
    BEQ LR5 CR1 last_tile ;;
    {{ store(cr.full) }} ; DEC LR5 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; ADD LR1 LR1 {{ cr.ichunks }} ; DEC LR3 1 ; BLT.S CR1 LR3 row ;;
    HALT ;;
{% endif %}
