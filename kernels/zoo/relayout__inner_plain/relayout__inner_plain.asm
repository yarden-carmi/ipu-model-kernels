{# Rows already have identical lanes; transpose the two row dimensions. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR6 CR0 ;;
outer:
    SET LR5 LR0 ; SET LR4 CR1 ;;
rows:
    SET LR3 LR5 ;;
    LD.MULT R0 LR3 {{cr.in0}} ;;
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for c in range((in0_d2 + 127) // 128) %}
    MULT.VE LR6 CR1 0 LR6 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.tail if loop.last else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 {% if not loop.last %}; LD.MULT R0 LR3 {{cr.in0}}{% else %}; ADD LR5 LR5 {{cr.plane}} ; INC LR4 1 ; BLT.S LR4 {{cr.rows}} rows{% endif %} ;;
{% endfor %}
{% else %}
    SET LR7 CR1 ;;
    INC LR7 1 ;;
chunk_loop:
    MULT.VE LR6 CR1 0 LR6 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; LD.MULT R0 LR3 {{cr.in0}} ; INC LR7 1 ; BLT.S LR7 {{cr.chunks}} chunk_loop ;;
    MULT.VE LR6 CR1 0 LR6 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; ADD LR5 LR5 {{cr.plane}} ; INC LR4 1 ; BLT.S LR4 {{cr.rows}} rows ;;
{% endif %}
    ADD LR0 LR0 {{cr.chunks}} ; INC LR2 1 ;;
    BLT.S LR2 {{cr.outer}} outer ;;
    HALT ;;
