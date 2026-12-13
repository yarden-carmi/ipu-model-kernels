{% if in0_d3 % 128 == 0 or in0_d3 < 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.{% if in0_d3 < 128 %}H{% else %}L{% endif %} {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.{% if in0_d3 < 128 %}H{% else %}L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR1 {{cr.rows}} copy ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
item:
{% if in0_d3 // 128 %}
    SET LR4 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
chunk:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.chunks}} chunk ;;
{% endif %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.H {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.items}} item ;;
{% endif %}
    HALT ;;
