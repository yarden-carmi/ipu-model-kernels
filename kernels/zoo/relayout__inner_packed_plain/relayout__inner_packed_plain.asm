{# Unpack the input row groups into padded output rows. #}
{% if in0_d3 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
plane:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
row:
{% if in0_d3 % 16 == 0 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% elif in0_d3 % 8 == 0 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; SET LR4 {{cr.indices0}} ; SET LR5 {{cr.indices1}} ;;
    SET LR6 {{cr.indices0}} ; SET LR7 {{cr.indices1}} ; ADDB LRD4 LR11 ;;
{% for i in range(in0_d3 // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8 {% endif %};;
{% endfor %}
{% else %}
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR3 LR11 ; SET LR8 CR0 ;;
    DEC LR8 1 ; DEC LR3 1 ;;
gather:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ; INC LR8 1 ; INC LR3 1 ; BLT.S LR8 {{cr.gather_end}} gather ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.row_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR10 1 ; INC LR12 1 ;;
    INC LR11 {{in0_d3 % 128}} ; BLT.S LR12 {{cr.pack}} next_row ;;
    SET LR11 CR0 ; SET LR12 CR0 ; INC LR1 1 ;;
next_row:
    BLT.S LR10 {{cr.height}} row ;;
    BEQ LR12 CR0 plane_done ;;
    INC LR1 1 ;;
plane_done:
    INC LR9 1 ;; BLT.S LR9 {{cr.planes}} plane ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
plane_wide:
    SET LR12 CR0 ;;
row_wide:
    SET LR10 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1 ;;
{% if in0_d3 // 128 > 1 %}
chunk_wide:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1 ; BLT.S LR10 {{cr.chunk_end}} chunk_wide ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% if in0_d3 % 128 %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.row_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR12 1 ;; BLT.S LR12 {{cr.height}} row_wide ;;
    INC LR9 1 ;; BLT.S LR9 {{cr.planes}} plane_wide ;;
{% endif %}
    HALT ;;
