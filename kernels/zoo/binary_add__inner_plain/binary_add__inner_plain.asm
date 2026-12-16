{# out0 rows per (d0, d1) group: R = d2 / 128; in1 row of (d0, d1, j) = d1 * in1_d0 * R + d0 * R + j #}
    SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR4 {{ cr.neg1 }} ; SET LR5 CR0 ;;
d0loop:
    SET LR2 LR7 ; SET LR3 CR0 ;;
d1loop:
{% for j in range(out0_d2 // 128) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR1 1 ; INC LR4 1 ;;
{% if loop.last %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 {{ in1_d0 * (out0_d2 // 128) - out0_d2 // 128 + 1 }} ; INC LR3 1 ; BLT.S LR3 {{ cr.nd1m1 }} d1loop ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
    INC LR7 {{ out0_d2 // 128 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.nd0m1 }} d0loop ;;
    HALT ;;
