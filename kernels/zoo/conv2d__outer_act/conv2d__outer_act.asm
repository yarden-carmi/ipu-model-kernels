{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ;;
x_tap_{{b}}:
    BLT.S LR7 CR0 omit_x_{{b}} ; SET LR4 LR7 ;;
    {% for i in range((in0_d2 + 127) // 128 - 1) %}ADD LR4 LR4 LR7 ;;{% endfor %}
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
    {% if padding == 0 and in0_d2 <= 128 %}
    SET LR9 LR4 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
fast_ci_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR2 ;;
    {% for ky in range(kh) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L fast_ci_{{b}}{% endif %} ;;
    {% endfor %}
    {% else %}
    SET LR9 LR4 ; SET LR12 CR0 ;;
ci_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR13 LR2 ; SET LR11 LR2 ;;
    {% if in0_d2 > 128 %}ADD LR14 LR9 CR1 ; LD.MULT R1 LR14 {{ cr.in0 }} ;;{% endif %}
    ADD LR9 LR9 {{ cr.stepc }} ;;
    {% for ky in range(kh) %}
    BLT.S LR13 CR0 omit_{{b}}_{{ky}} ;;
    BGE.S LR13 {{ cr.bounds }}.L omit_{{b}}_{{ky}} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; B next_y_{{b}}_{{ky}} ;;
omit_{{b}}_{{ky}}:
    INC LR5 1 ;;
next_y_{{b}}_{{ky}}:
    INC LR5 1 {% if not loop.last %}; INC LR13 1 ; INC LR11 1{% else %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{b}}{% endif %} ;;
    {% endfor %}
    {% endif %}
    B next_x_{{b}} ;;
omit_x_{{b}}:
    ADD LR5 LR5 {{ cr.channels }}.H ;;
next_x_{{b}}:
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ;
    {% if padding %} DEC LR3 {{ padding }} {% endif %} ;;
output_x:
    SET LR2 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
output_y:
    SET LR5 CR0 ;;
    {% for b in range(ob) %}{{ block(b) }}{% endfor %}
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H output_y ;;
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L output_x ;;
    HALT ;;
