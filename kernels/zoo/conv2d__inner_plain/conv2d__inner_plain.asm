{% set qi = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro tap(y,x) %}
    BLT.S LR5 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR5 {{cr.in0_d2}} skip_{{y}}_{{x}} ;;
    SET LR6 LR4 ; SET LR11 CR0 ;;
{% if x == 0 %}    INC LR11 1 ;;{% elif x == 2 %}    DEC LR11 1 ;;{% endif %}
{% for chunk in range((in0_d1 + 127)//128) %}
{% set count = [128, in0_d1 - chunk*128] | min %}
    LD.MULT R0 LR3 {{cr.weights}} ; SET LR7 CR0 ;;
    INC LR3 1 ;;
    DEC LR7 1 ; SET LR10 CR0 ;;
    INC LR10 {{count - 1}} ;;
    LD.MULT.CYCLIC LR6 {{cr.clean}} LR13 ;;
{% if count > 1 %}
chan_{{y}}_{{x}}_{{chunk}}:
    MULT.RC.VE LR{{12+x}} LR7 0 LR11 {{ds}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{cr.clean}} LR13 ; INC LR7 1 ; INC LR6 1 ; DEC LR10 1 ;;
    BGT.S LR10 CR0 chan_{{y}}_{{x}}_{{chunk}} ;;
{% endif %}
    MULT.RC.VE LR{{12+x}} LR7 0 LR11 {{ds}} {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR6 1 ;;
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    INC LR3 {{(in0_d1 + 127)//128}} ;;
end_{{y}}_{{x}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    SET LR12 LR13 ; SET LR14 LR13 ;;
    DEC LR12 1 ; INC LR14 1 ;;
    SET LR6 CR0 ;;
copy_input:
    LD.MULT.CYCLIC LR6 {{cr.in0}} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.width}}.L {{qi}} {{cr.clean}} LR6 ;;
    INC LR6 1 ;;
    BLT.S LR6 {{cr.input_rows}} copy_input ;;
row:
    SET LR3 CR0 ; SET LR8 CR0 ;;
channel:
    LD.MULT.CYCLIC LR3 {{cr.weights}} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR3 1 ;;
    SET LR5 LR1 ; SET LR4 LR2 ;;
    DEC LR5 1 ; SUB LR4 LR4 {{cr.in0_d1}} ;;
{% for y in range(3) %}
{% for x in range(3) %}{{tap(y,x)}}{% endfor %}
{% if y < 2 %}    INC LR5 1 ; ADD LR4 LR4 {{cr.in0_d1}} ;;{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.width}}.L {{cr.qf_out0}}.L {{cr.out0}} LR9 ;;
    INC LR9 1 ; INC LR8 1 ;;
    BLT.S LR8 {{cr.out0_d1}} channel ;;
    ADD LR2 LR2 {{cr.in0_d1}} ; INC LR1 1 ;;
    BLT.S LR1 {{cr.in0_d2}} row ;;
    HALT ;;
