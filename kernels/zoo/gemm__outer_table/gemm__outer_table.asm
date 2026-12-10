{% set q = cr.qf_in0 ~ '.L' %}
{% set bq = cr.qf_in1 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set groups = (s0_k + 127) // 128 %}
{% macro pixel(width, next_row=false) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{bq}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{width}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1{% if next_row %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.in1}} LR0{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ; SET LR11 CR0 ;;
    DEC LR7 1 ; DEC LR2 1 ; INC LR4 1 ;;
{% for i in range(5) %}
    LD.LUT {{i}} {{cr.lut}} LR7 ; INC LR7 1{% if loop.first %} ; INC LR11 128{% endif %} ;;
{% endfor %}
    SET LR1 CR1 ; LD.MULT R1 LR0 {{cr.w}} ;;
    INC LR7 125{% if groups == 1 %} ; LD.MULT.CYCLIC LR0 {{cr.in0}} LR11{% endif %} ;;
    # Hardsigmoid is the clipped ramp relu6(x + 3) times LUT(-2).
    # Looking up the slope avoids rounding small positive gates to zero at -3.
    MULT.EE LR7 CR1 0 LR0 {{cr.one}}.L {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE generic {{cr.one}}.L {{q}} {{cr.gate}} LR1 ;;
channel:
{% if groups == 1 %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{cr.w}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.one}}.L {{q}} ; AGG.SUM.FIRST LR0 {{cr.one}}.L ;;
{% else %}
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    DEC LR5 1 ; INC LR4 1 ; INC LR6 {{groups}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.one}}.L {{q}} ; AGG.SUM.FIRST LR0 {{cr.one}}.L ; LD.MULT R0 LR4 {{cr.w}} ;;
dot:
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR11 ; INC LR5 1 ;;
{% endif %}
    MULT.RC.VV LR11 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR0 {{ds}} ; INC LR4 1{% if groups > 1 %} ; DEC LR6 1 ; BEQ LR6 CR1 activate{% endif %} ;;
{% if groups > 1 %}
    LD.MULT R0 LR4 {{cr.w}} ; B dot ;;
activate:
{% endif %}
    MULT.VE LR11 CR1 0 LR0 {{cr.one}}.L {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{cr.one}}.L {{q}} {{cr.gate}} LR0 ; LD.MULT R0 LR1 {{cr.gate}} ;;
    LD.MULT.CYCLIC LR0 {{cr.gate}} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{cr.one}}.L {{q}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.one}}.L {{bq}} {{cr.gate}} LR0 ;;
    ADD LR9 LR2 CR1 ; LD.MULT.CYCLIC LR9 {{cr.in1}} LR0 ;;
    LD.MULT R0 LR0 {{cr.gate}} ; SET LR3 {{cr.tiles}} ;;
    DEC LR3 1 ; BEQ LR3 CR1 last ;;
pixel_loop:
    {{pixel(cr.spatial ~ '.L', true)}} ; DEC LR3 1 ; BNE LR3 CR1 pixel_loop ;;
last:
    {{pixel(cr.tail ~ '.L')}} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    HALT ;;
