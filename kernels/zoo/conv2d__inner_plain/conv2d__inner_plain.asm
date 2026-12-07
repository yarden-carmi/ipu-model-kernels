{% macro step(r,n) %}
{% for i in range(0,n,255) %} INC {{r}} {{ [255,n-i]|min }} ;; {% endfor %}
{% endmacro %}
{% set chunks = (in0_d3 + 127) // 128 %}
{% set oh = (h - kh) // stride + 1 %}
{% set ow = (w - kw) // stride + 1 %}
 {{step('LR12',kh)}}
 {{step('LR13',cin)}}
channel:
 LD.MULT.CYCLIC LR0 {{cr.weights}} LR15 ; SET LR1 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
 INC LR0 1 ;;
 MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
py:
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 LR2 ;;
px:
 SET LR8 LR0 ; SET LR9 LR7 ; SET LR10 CR0 ;;
ic:
 SET LR11 CR0 ;;
ky:
 LD.MULT.CYCLIC LR9 {{cr.in0}} LR15 ;;
 LD.MULT R0 LR8 {{cr.weights}} ; INC LR11 1 ;;
 MULT.RC.VV LR6 R0 0 LR15 {{cr.valid}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.valid}}.L ; INC LR8 1 ; INC LR9 {{chunks}} ; BLT.S LR11 LR12 ky ;;
 {{step('LR9',(in0_d2-kh)*chunks)}}
 INC LR10 1 ; BLT.S LR10 LR13 ic ;;
 INC LR4 1 ; INC LR5 1 ; INC LR6 32 ;;
 {% if ow > 4 %}
 SET LR14 CR0 ;; INC LR14 128 ;; BLT.S LR6 LR14 no_wrap ;;
 SET LR6 CR0 ; INC LR7 1 ;;
no_wrap:
 {% endif %}
 SET LR14 CR0 ;; INC LR14 {{ow}} ;; BLT.S LR5 LR14 px ;;
 {{step('LR2',stride*chunks)}}
 INC LR1 1 ; SET LR14 CR0 ;; INC LR14 {{oh}} ;; BLT.S LR1 LR14 py ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
 INC LR3 1 ;;
 {{step('LR0',cin*kh)}}
 SET LR14 CR0 ;; {{step('LR14',cout)}}
 BLT.S LR3 LR14 channel ;;
 HALT ;;
