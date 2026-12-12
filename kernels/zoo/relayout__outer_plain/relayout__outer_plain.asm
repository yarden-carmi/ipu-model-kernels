{% set chunks = (in0_d1 + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    SET LR3 CR0 ; DEC LR2 1 ;;
outer:
{% if chunks <= 32 %}
{% for c in range(chunks) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds if loop.last else cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 {% if loop.last %}; INC LR3 1 ; BLT.S LR3 {{cr.outer_last}} outer{% endif %} ;;
{% endfor %}
{% else %}
    SET LR4 CR0 ;;
chunk:
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR4 {{cr.chunk_last}} chunk ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR3 {{cr.outer_last}} outer ;;
{% endif %}
    HALT ;;
