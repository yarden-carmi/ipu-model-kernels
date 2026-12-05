{# Each pixel is an input row per channel block. Keep it in R0 while
   streaming the corresponding output-channel coefficient vectors. #}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}

    SET LR14 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR12 CR0 ;;
    {{ offset('LR12', -(in0_d3 + 1) * ib) }}
out_y:
    SET LR3 CR0 ;; DEC LR3 1 ;;
out_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR14 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
    MULT.RC.VE LR14 CR1 0 LR14 {{ ds }} {{ qi }} ; ACC.ADD ; SET LR6 LR2 ; SET LR4 LR12 ; INC LR5 1 ;;
    SET LR11 CR0 ;;
ky_{{b}}:
    SET LR7 LR3 ; SET LR9 LR4 ; SET LR13 CR0 ;;
kx_{{b}}:
    BLT.S LR6 CR0 skip_{{b}} ;;
    BGE.S LR6 {{ cr.height }} skip_{{b}} ;;
    BLT.S LR7 CR0 skip_{{b}} ;;
    BGE.S LR7 {{ cr.width }} skip_{{b}} ;;
{% for c in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
ic_{{b}}_{{c}}:
    SET LR15 LR8 ; INC LR8 1 ; INC LR5 1 ; MULT.RC.VE LR14 LR15 0 LR14 {{ ds }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; BLT.S LR8 {{ cr.channels ~ ('.H' if loop.last else '.L') }} ic_{{b}}_{{c}} ;;
    INC LR9 1 ;;
{% endfor %}
    B tap_end_{{b}} ;;
skip_{{b}}:
    ADD LR5 LR5 {{ cr.tap_rows }} ; INC LR9 {{ ib }} ;;
tap_end_{{b}}:
    INC LR7 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.two }} kx_{{b}} ;;
    INC LR6 1 ; INC LR11 1 ; ADD LR4 LR4 {{ cr.row_step }} ; BLT.S LR11 {{ cr.two }} ky_{{b}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if loop.last else ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endfor %}
    INC LR3 1 ; INC LR12 {{ ib }} ; BLT.S LR3 {{ cr.ends }}.L out_x ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.ends }}.H out_y ;;
    HALT ;;
