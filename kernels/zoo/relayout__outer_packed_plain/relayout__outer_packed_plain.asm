{# Copy the common packed layout, masking each band's last partial row. #}
{% if (in0_d0 * in0_d1) % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR2 1 ;;
{% if in0_d2 * ((in0_d0 * in0_d1) // 128) > 1 %}
copy:
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR1 {{cr.loop_end}} copy ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
band:
{% if (in0_d0 * in0_d1) // 128 %}
    SET LR4 CR0 ;;
full:
    LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.full_rows}} full ;;
{% endif %}
{% if (in0_d0 * in0_d1) % 128 %}
    LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endif %}
    INC LR3 1 ;;
    BLT.S LR3 {{cr.bands}} band ;;
    HALT ;;
{% endif %}
