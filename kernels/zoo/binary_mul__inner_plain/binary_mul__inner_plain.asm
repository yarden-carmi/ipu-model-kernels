    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ; DEC LR2 1 ;;
    SET LR13 CR0 ;;
    BNE {{ cr.width }} LR14 plane ;;
    BEQ LR6 CR0 packed_setup ;;
plane:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
row:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
element:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR7 1 ; INC LR13 1 ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ; INC LR12 1 ;;
    BNE LR7 {{ cr.width }} not_row_end ;;
    INC LR6 1 ;;
    BEQ LR6 {{ cr.height }} plane_end ;;
    SET LR7 CR0 ; BEQ LR13 {{ cr.lanes }} row_store ;;
    B row ;;
not_row_end:
    BNE LR13 {{ cr.lanes }} no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.plane_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
no_store:
    BNE LR12 {{ cr.lanes }} element ;;
    B row_continue ;;
row_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.plane_tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ; B row ;;
row_continue:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; B element ;;
plane_end:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.plane_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    SET LR13 CR0 ;;
    BLT.S LR3 {{ cr.planes }} plane ;;
    HALT ;;
packed_setup:
    SET LR3 CR0 ;;
packed_loop:
    SET LR8 LR4 ; SET LR9 LR5 ; SET LR10 LR4 ;;
    SET LR11 LR5 ;;
    {% for r in range(4) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    {% for j in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if j > 0 %}; ADDBI LRD8 8{% endif %}{% if r > 0 or j > 0 %} ; ADDBI LRD10 8{% endif %} ;;
    {% endfor %}
    SET LR8 LR4 ; SET LR9 LR5 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 LR15 packed_loop ;;
    HALT ;;
