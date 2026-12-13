{% macro dot(slot, lane) -%}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST {{ lane }} {{ cr.widths }}.L
{%- endmacro %}

    INC LR10 128 ; INC LR12 128 ;;
head:
    SET LR4 LR1 ; SET LR11 {{ cr.m_n }}.L ; SET LR14 CR0 ;;
pair:
    ADD LR5 LR4 {{ cr.a_stride }} ; SET LR6 LR2 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    SET LR8 {{ cr.m_n }}.H ; DEC LR7 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR12 ;;
    DEC LR8 1 ; LD.MULT R0 LR6 {{ cr.in1 }} ;;
columns:
    {{ dot('LR9', 'LR7') }} ; INC LR7 1 ;;
    {{ dot('LR10', 'LR8') }} ; INC LR8 1 ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in1 }} ; BLT.S LR7 LR15 columns ;;
    {{ dot('LR9', 'LR7') }} ; INC LR7 1 ; ADD LR4 LR5 {{ cr.a_stride }} ;;
    {{ dot('LR10', 'LR8') }} ; INC LR8 1 ; LD.MULT R0 LR3 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.widths }}.H {{ cr.qf_bias }}.L ; ACC.ADD ; LD.MULT R1 LR14 {{ cr.row_bias }} ;;
    MULT.VE LR12 CR1 0 LR0 {{ cr.widths }}.H {{ cr.qf_row_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; DEC LR11 2 ; INC LR14 1 ;;
    INC LR3 1 ; BNE LR11 CR0 pair ;;
    ADD LR2 LR2 {{ cr.m_n }}.H ; INC LR9 {{ s0_k }} ; INC LR10 {{ s0_k }} ;;
    BEQ LR2 {{ cr.rhs_end }} done ;;
    BLT.S LR9 LR12 head ;;
    SET LR9 CR0 ; SET LR10 LR12 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
