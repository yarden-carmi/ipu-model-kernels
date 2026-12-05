{% macro coef() %}INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0{% endmacro %}
{% macro mac() %}INC LR7 1 ; MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
{% macro store(ds) %}INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endmacro %}
{% if k == 384 and n == 384 %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 128 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    ADD LR9 LR8 LR8 ;;
    ADD LR10 LR9 LR8 ;;
    DEC LR11 1 ; INC LR12 125 ; SET LR13 CR0 ;;
    INC LR13 127 ; SET LR4 LR11 ; SET LR2 LR11 ;;
    SUB LR15 LR11 {{ cr.ochunks }} ;;
{% for t in range(3) %}
    # Keep both bias components and the first weight of panel 1 resident.
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR8 ; SET LR1 {{ cr.start }} ; SET LR3 {{ cr.m }} ;;
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR9 ; INC LR15 1 ;;
    ADD LR5 LR4 CR1 ; DEC LR1 1 ;;
    ADD LR4 LR5 LR8 ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR10 ; SET LR2 LR15 ;;
row_fast_{{ t }}:
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 LR5 ; INC LR1 1 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ; SET LR7 LR11 ;;
panel_fast_{{ t }}_0:
    {{ mac() }} ; {{ coef() }} ; BLT.S LR7 LR12 panel_fast_{{ t }}_0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 2 ; SET LR7 LR0 ;;
    MULT.RC.VE LR10 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.coeff }} LR0 ;;
panel_fast_{{ t }}_1:
    {{ mac() }} ; {{ coef() }} ; BLT.S LR7 LR12 panel_fast_{{ t }}_1 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR7 LR11 ; DEC LR3 1 ;;
panel_fast_{{ t }}_2:
    {{ mac() }} ; {{ coef() }} ; BLT.S LR7 LR12 panel_fast_{{ t }}_2 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR2 3 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S CR0 LR3 row_fast_{{ t }} ;;
{% endfor %}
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
{% if k == 384 %}
{% for p in range(3) %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR7 LR11 ;;
panel_{{ p }}:
    {{ mac() }} ; {{ coef() }} ; BLT.S LR7 LR10 panel_{{ p }} ;;
{% if p < 2 %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ coef() }} ; INC LR6 1 ;;
{% else %}
    {{ mac() }} ; BEQ LR5 CR1 last_tile ;;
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
    {{ mac() }} ; BEQ LR5 CR1 last_tile ;;
{% endif %}
    {{ store(cr.full) }} ; DEC LR5 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; ADD LR1 LR1 {{ cr.ichunks }} ; DEC LR3 1 ; BLT.S CR1 LR3 row ;;
    HALT ;;
{% endif %}
