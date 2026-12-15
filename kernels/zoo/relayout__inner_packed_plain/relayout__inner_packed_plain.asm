{# Scalar gather in a 36-height period, where both packed layouts repeat. #}
{% macro block(label, height) %}
{% set w = in0_d3 %}
{% set istep = ((9*w + 255)//256)*2 %}
{% for g in range((height+3)//4) %}
{% set count = [4,height-g*4]|min %}
{% for r in range((4*w+127)//128) %}
{% set start = r*128 %}
{% set end = [start+128,count*w]|min %}
{% if start < end %}
{% for y in range(count) %}
{% set a = [start,y*w]|max %}
{% set b = [end,(y+1)*w]|min %}
{% if a < b %}
{% set ipos = ((g*4+y)%9)*w + a-y*w %}
{% set n = b-a %}
{% for part in range((n+126)//128+1) %}
{% set off = part*128-(ipos%128) if part else 0 %}
{% set lo = [0,off]|max %}
{% set hi = [n,(part+1)*128-(ipos%128)]|min %}
{% if lo < hi %}
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{% set row = ((g*4+y)//9)*istep + (ipos+lo)//128 %}
{% if row %}    INC LR3 {{row}} ;;{% endif %}
    LD.MULT R0 LR3 {{cr.in0}} ; DEC LR4 1 ; DEC LR5 1 ;;
{% if (ipos+lo)%128 %}    INC LR4 {{(ipos+lo)%128}} ;;{% endif %}
{% if a-start+lo %}    INC LR5 {{a-start+lo}} ;;{% endif %}
{% set length = hi-lo %}
{% if length // 4 %}
{% if length // 4 > 1 %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR6 {{length//4-1}} ;;
{{label}}_{{g}}_{{r}}_{{y}}_{{part}}:
{% endif %}
{% for i in range(4) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 {% if i == 3 and length//4 > 1 %}; INC LR7 1 ; BLT.S LR7 LR6 {{label}}_{{g}}_{{r}}_{{y}}_{{part}}{% endif %} ;;
{% endfor %}
{% endif %}
{% for i in range(length % 4) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ;;
{% endfor %}
{% endif %}
{% endfor %}
{% endif %}
{% endfor %}
{% if end-start == 128 %}
    ACTIVATE.QUANTIZE identity {{cr.full0}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% elif count == 4 %}
    ACTIVATE.QUANTIZE identity {{cr.full1}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% else %}
    ACTIVATE.QUANTIZE identity {{cr.last0}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR8 CR0 ;;
plane:
    SET LR9 CR0 ;;
{% if in0_d2 // 36 %}
period:
    {{block('period',36)}}
    INC LR2 {{4*((9*in0_d3+255)//256)*2}} ; INC LR9 1 ;;
{% if in0_d2 // 36 > 1 %}
    SET LR10 CR0 ;; INC LR10 {{in0_d2//36}} ;;
    BLT.S LR9 LR10 period ;;
{% endif %}
{% endif %}
{% if in0_d2 % 36 %}
    {{block('remainder',in0_d2%36)}}
    INC LR2 {{((in0_d2%36+8)//9)*((9*in0_d3+255)//256)*2}} ;;
{% endif %}
    INC LR8 1 ; BLT.S LR8 LR14 plane ;;
    HALT ;;
