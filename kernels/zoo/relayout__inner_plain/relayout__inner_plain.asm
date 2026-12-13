{% macro slot(s) %}
    SET LR1 LR4 ; SET LR6 CR0 ;;
    {% if s %}
    {% for i in range(((in0_d3 + 127) // 128) // 255) %} INC LR1 255 ;; {% endfor %}
    {% if ((in0_d3 + 127) // 128) % 255 %} INC LR1 {{ ((in0_d3 + 127) // 128) % 255 }} ;; {% endif %}
    {% endif %}
slot{{s}}_loop:
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR1 LR1 {{cr.planestride}} ; INC LR6 1 ; INC LR5 1 ; BLT.S LR5 LR15 slot{{s}}_keep ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
slot{{s}}_keep:
    BLT.S LR6 {{cr.chlast}} slot{{s}}_loop ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR15 CR0 ; DEC LR2 1 ;;
    INC LR15 126 ; SET LR14 CR0 ;;
    INC LR14 127 ;;
batch:
    SET LR7 CR0 ; SET LR9 CR0 ; SET LR11 LR10 ;;
xloop:
    SET LR12 CR0 ; SET LR4 LR11 ;;
yloop:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{ slot(0) }}
    {% if in0_d2 % 2 %}
    BLT.S LR12 {{cr.ylast}} second_present ;;
    {% else %}
    BEQ CR0 CR0 second_present ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {% if in0_d1 % 128 %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% endif %}
    {% if (2 * in0_d1 + 127) // 128 > (in0_d1 + 127) // 128 %}
    SET LR1 CR0 ;;
zero_rows:
    ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR1 1 ; BLT.S LR1 {{cr.zerolast}} zero_rows ;;
    {% endif %}
    BEQ CR0 CR0 group_done ;;
    {% endif %}
second_present:
    {{ slot(1) }}
    {% if (2 * in0_d1) % 128 %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% endif %}
group_done:
    {% for i in range((2 * ((in0_d3 + 127) // 128)) // 255) %} INC LR4 255 ;; {% endfor %}
    {% if (2 * ((in0_d3 + 127) // 128)) % 255 %} INC LR4 {{(2 * ((in0_d3 + 127) // 128)) % 255}} ; {% endif %} INC LR12 2 ; BLT.S LR12 {{cr.ylast}} yloop ;;
    INC LR7 1 ; INC LR9 1 ; BLT.S LR7 LR14 lane_ok ;;
    SET LR7 CR0 ; INC LR11 1 ;;
lane_ok:
    BLT.S LR9 {{cr.xlast}} xloop ;;
    ADD LR10 LR10 {{cr.batchstride}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
