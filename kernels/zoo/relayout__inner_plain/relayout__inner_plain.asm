{# Reorder whole rows; lane dimension is unchanged. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR7 CR0 ;;
outer:
    SET LR3 LR2 ; SET LR4 CR0 ;;
inner:
    SET LR5 LR3 ; SET LR6 CR0 ;;
{% if (in0_d2 + 127) // 128 > 1 %}
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ;;
rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR5 1 ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{cr.rowlimit}} rows ;;
{% else %}
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% if ((out0_d2 + 767) // 768) * 6 > ((in0_d2 + 127) // 128) %}
{% if ((out0_d2 + 767) // 768) * 6 - ((in0_d2 + 127) // 128) <= 32 %}
{% for i in range(((out0_d2 + 767) // 768) * 6 - ((in0_d2 + 127) // 128)) %}
    ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endfor %}
{% else %}
    SET LR6 CR0 ;;
pad:
    ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR6 1 ; BLT.S LR6 {{cr.padlimit}} pad ;;
{% endif %}
{% endif %}
    ADD LR3 LR3 {{cr.instep}} ; INC LR4 1 ; BLT.S LR4 {{cr.dim1}} inner ;;
    ADD LR2 LR2 {{cr.chunks}} ;;
    INC LR7 1 ; BLT.S LR7 {{cr.dim0}} outer ;;
    HALT ;;
