{# Build the scalar in both arithmetic modes, then gather the transpose. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    BEQ {{ cr.in0_d2 }} CR1 single_plane ;;
plane:
    SET LR4 CR0 ; SET LR5 LR1 ; SET LR6 CR0 ;;
column:
    SET LR7 LR5 ; SET LR8 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
gather:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ;;
    ADD LR7 LR7 {{ cr.input_chunks }} ; INC LR8 1 ; ADDBI LRD12 1 ;;
    BEQ LR8 {{ cr.in0_d2 }} store_tail ;;
    BNE LR8 LR9 gather ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; INC LR9 128 ; B gather ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR4 1 ; INC.MODP2 LR6 CR1 7 ;;
    BNE LR6 CR0 same_chunk ;;
    INC LR5 1 ;;
same_chunk:
    SET LR9 CR0 ;;
    INC LR9 128 ; BLT.S LR4 {{ cr.in0_d3 }} column ;;
    ADD LR1 LR1 {{ lr.input_plane }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.planes }} plane ;;
    HALT ;;
single_plane:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
single_loop:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD4 7 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR6 1 ; INC LR5 1 ;;
    BEQ LR5 {{ cr.in0_d3 }} single_next_plane ;;
    BNE LR6 LR9 single_loop ;;
    SET LR6 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; B single_loop ;;
single_next_plane:
    INC LR2 1 ;;
    BEQ LR2 {{ cr.planes }} single_done ;;
    INC LR1 1 ; B single_plane ;;
single_done:
    HALT ;;
