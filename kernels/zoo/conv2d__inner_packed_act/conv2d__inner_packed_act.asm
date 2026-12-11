{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ob = (out0_d1 + 127) // 128 %}
{# Keep the original output-channel broadcast MAC, but walk packed input
   rows horizontally. Resolve each tap's row and lane before streaming Ci. #}
{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ;;
x_tap_{{b}}:
    SET LR6 LR2 ; SET LR12 CR0 ;;
y_tap_{{b}}:
    BLT.S LR7 CR0 omit_{{b}} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_{{b}} ;;
    BLT.S LR6 CR0 omit_{{b}} ;;
    BGE.S LR6 {{ cr.bounds }}.L omit_{{b}} ;;
    SET LR11 LR6 ; SET LR4 CR0 ; SET LR10 LR7 ;;
y_group_{{b}}:
    BLT.S LR11 LR14 y_slot_{{b}} ;;
    DEC LR11 9 ; ADD LR4 LR4 {{ cr.packing }}.L ; BEQ CR0 CR0 y_group_{{b}} ;;
y_slot_{{b}}:
    BEQ LR11 CR0 x_row_{{b}} ;;
    ADD LR10 LR10 {{ cr.packing }}.H ; DEC LR11 1 ; BEQ CR0 CR0 y_slot_{{b}} ;;
x_row_{{b}}:
    BLT.S LR10 LR13 start_ci_{{b}} ;;
    DEC LR10 128 ; INC LR4 1 ; BEQ CR0 CR0 x_row_{{b}} ;;
start_ci_{{b}}:
    SET LR9 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
ci_{{b}}:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR4 LR4 {{ cr.stepc }} ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR9 1 ; BLT.S LR9 {{ cr.channels }}.L ci_{{b}} ;;
    BEQ CR0 CR0 next_y_{{b}} ;;
omit_{{b}}:
    ADD LR5 LR5 {{ cr.channels }}.H ;;
next_y_{{b}}:
    INC LR6 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.ends }}.L y_tap_{{b}} ;;
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; DEC LR1 1 ;;
    INC LR13 128 ; INC LR14 9 {% if padding %}; DEC LR3 {{ padding }}{% endif %} ;;
output_x:
    SET LR2 CR0 ;;
    {% if padding %}DEC LR2 {{ padding }} ;;{% endif %}
output_y:
    SET LR5 CR0 ;;
    {% for b in range(ob) %}{{ block(b) }}{% endfor %}
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H output_y ;;
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L output_x ;;
    HALT ;;
