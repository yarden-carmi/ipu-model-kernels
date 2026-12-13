{% macro slot(s) %}
    {% if in0_d1 % 4 and s >= in0_d1 % 4 %}
    BLT.S LR13 {{cr.channels}} slot{{s}}_present ;;
    SET LR8 CR0 ;;
    {% if s == in0_d1 % 4 and (s * in0_d3) % 128 %}
    SET LR3 CR0 ; INC LR3 {{128 - (s * in0_d3) % 128}} ;;
    {% endif %}
slot{{s}}_zero:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR8 1 ;;
    BLT.S LR5 LR15 slot{{s}}_zero_keep ;;
    {% if s == in0_d1 % 4 and (s * in0_d3) % 128 %}
    BLT.S LR3 LR8 slot{{s}}_allzero ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    BEQ CR0 CR0 slot{{s}}_zero_stored ;;
slot{{s}}_allzero:
    {% endif %}
    ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    {% if s == in0_d1 % 4 and (s * in0_d3) % 128 %}
slot{{s}}_zero_stored:
    {% endif %}
    DEC LR5 1 ;;
slot{{s}}_zero_keep:
    BLT.S LR8 {{cr.width}} slot{{s}}_zero ;;
    BEQ CR0 CR0 slot{{s}}_done ;;
slot{{s}}_present:
    {% endif %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR1 LR4 ;;
    {% if s %} {% for i in range(s) %} ADD LR1 LR1 {{cr.planestride}} ;; {% endfor %} {% endif %}
    SET LR7 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
slot{{s}}_loop:
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR8 1 ;;
    INC LR7 1 ; BLT.S LR5 LR15 slot{{s}}_keep ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
slot{{s}}_keep:
    {% if in0_d3 > 128 %}
    BLT.S LR7 LR14 slot{{s}}_next ;;
    SET LR7 CR0 ; INC LR1 1 ;;
    BLT.S LR8 {{cr.width}} slot{{s}}_reload ;;
    BEQ CR0 CR0 slot{{s}}_next ;;
slot{{s}}_reload:
    LD.MULT R0 LR1 {{cr.in0}} ;;
slot{{s}}_next:
    {% endif %}
    BLT.S LR8 {{cr.width}} slot{{s}}_loop ;;
slot{{s}}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR15 127 ; INC LR14 128 ; DEC LR2 1 ;;
batch:
    SET LR11 CR0 ; SET LR12 LR10 ;;
row:
    SET LR13 CR0 ; SET LR4 LR12 ;;
group:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{ slot(0) }}
    {{ slot(1) }}
    {{ slot(2) }}
    {{ slot(3) }}
    {% if (4 * in0_d3) % 128 %}
    {% if in0_d1 % 4 %}
    BLT.S LR13 {{cr.channels}} group_full_tail ;;
    {% if ((in0_d1 % 4 * in0_d3 + 127) // 128) == ((4 * in0_d3 + 127) // 128) %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% else %}
    ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% endif %}
    BEQ CR0 CR0 group_tail_done ;;
group_full_tail:
    {% endif %}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
group_tail_done:
    {% endif %}
    ADD LR4 LR4 {{cr.groupstride}} ; INC LR13 1 ; BLT.S LR13 {{cr.channels}} group ;;
    INC LR12 {{(in0_d3 + 127) // 128}} ; INC LR11 1 ; BLT.S LR11 {{cr.height}} row ;;
    ADD LR10 LR10 {{cr.batchstride}} ; INC LR9 1 ; BLT.S LR9 {{cr.batches}} batch ;;
    HALT ;;
