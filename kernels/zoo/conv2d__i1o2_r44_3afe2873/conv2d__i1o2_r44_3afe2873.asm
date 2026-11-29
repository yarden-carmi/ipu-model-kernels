{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% macro addimm(reg, n) %}{% for i in range((n + 126) // 127) %}INC {{reg}} {{ [127, n - i * 127] | min }} ;; {% endfor %}{% endmacro %}
{% macro tap(y,x) %}
    SET LR11 LR8 ;; {% if y %}INC LR11 {{y}} ;;{% endif %} BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;
    SET LR11 LR9 ;; {% if x %}INC LR11 {{x}} ;;{% endif %} BLT.S LR11 CR0 skip_{{y}}_{{x}} ;;
    BGE.S LR11 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;
    SET LR12 LR6 ;; {{addimm('LR12', (y * in0_d3 + x) * ib)}}
{% for b in range(ib) %}
    LD.MULT R0 LR12 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ; INC LR12 1 ;;
    INC LR5 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ds}} {{qi}} ; AGG.SUM LR10 {{ds}} ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR14 ;;
    INC LR5 1 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ds}} {{qi}} ; AGG.SUM LR10 {{ds}} ;;
{% endfor %}
    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    ADD LR5 LR5 {{cr.plane}} ;; ADD LR5 LR5 {{cr.plane}} ;;
end_{{y}}_{{x}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;; SET LR14 CR0 ;;
out_channel:
    SET LR1 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
{% if padding %}    DEC LR7 {{padding * (in0_d3 + 1) * ib}} ; DEC LR9 {{padding}} ;; {% endif %}
out_pair:
    LD.MULT R0 LR4 {{cr.weights}} ;;
    MULT.EE LR14 CR0 0 LR14 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
    SET LR2 CR0 ; SET LR8 CR0 ; SET LR6 LR7 ;; SET LR10 CR0 ; SET LR15 CR0 ;;
{% if padding %}    DEC LR8 {{padding}} ;; {% endif %}
pixel:
    SET LR5 LR4 ;; LD.MULT R0 LR5 {{cr.weights}} ;; INC LR5 1 ;;
    MULT.EE LR14 CR1 0 LR14 {{ds}} {{qi}} ; AGG.SUM.FIRST LR10 {{cr.one}}.L ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
    INC LR10 1 ; INC LR2 1 ; INC LR8 {{stride}} ;;
    {{addimm('LR6', stride * in0_d3 * ib)}}
    SET LR11 CR0 ;; {{addimm('LR11', out0_d2)}} BLT.S LR2 LR11 pixel ;;
    BNE LR15 CR0 full_store ;;
    SET LR11 LR1 ;; INC LR11 1 ;; SET LR12 CR0 ;; {{addimm('LR12', out0_d3)}} BGE.S LR11 LR12 tail_store ;;
    SET LR15 CR1 ; SET LR2 CR0 ; SET LR8 CR0 ;; SET LR6 LR7 ;;
{% if padding %}    DEC LR8 {{padding}} ;; {% endif %}
    {{addimm('LR6', stride * ib)}}
    INC LR9 {{stride}} ;; B pixel ;;
full_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.packed}}.L {{qo}} {{cr.out0}} LR3 ;;
    DEC LR9 {{stride}} ;; B next_pair ;;
tail_store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR3 ;;
next_pair:
    INC LR3 1 ; INC LR1 2 ; INC LR9 {{2 * stride}} ;;
    {{addimm('LR7', 2 * stride * ib)}}
    SET LR11 CR0 ;; {{addimm('LR11', out0_d3)}} BLT.S LR1 LR11 out_pair ;;
    INC LR0 1 ;; {{addimm('LR4', 1 + 2 * kh * kw * ib)}}
    SET LR11 CR0 ;; {{addimm('LR11', out0_d1)}} BLT.S LR0 LR11 out_channel ;;
    HALT ;;
