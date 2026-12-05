{# out = in * 0.125 (one scalar). in0 read with dim 2 on the lanes; out0 written with dim 2 on the lanes, rows [0, 3, 1].
   One row per word: MULT (row loaded one word ahead), ACC.ADD.FIRST, ACTIVATE.QUANTIZE, LD.MULT of the next row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.neg1 }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
body:
{% for k in range(24) %}
{% set h = 'H' if k % 2 == 0 else 'L' %}
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds_pair }}.{{ h }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.{{ h }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; {% if k == 23 %}ADD LR1 LR1 {{ cr.dwrap }}{% elif k % 2 == 1 %}ADD LR1 LR1 {{ cr.d393 }}{% else %}INC LR1 1{% endif %} ; INC LR2 1{% if k == 23 %} ; BLT.S LR2 {{ cr.lim }} body{% endif %} ;;
{% endfor %}
    HALT ;;
