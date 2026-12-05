{% macro column(k) %}
    SET LR6 LR0 ;;
    {% if k == 0 %} DEC LR6 1 ;; {% elif k == 2 %} INC LR6 1 ;; {% endif %}
    BLT.S LR6 CR0 skip_{{k}} ;;
    BGE.S LR6 {{cr.width}} skip_{{k}} ;;
    SET LR7 CR0 ; SET LR11 CR0 ;;
    {% if k == 0 %} SUB LR8 LR2 {{cr.cin}} ;; {% elif k == 1 %} SET LR8 LR2 ;; {% else %} ADD LR8 LR2 {{cr.cin}} ;; {% endif %}
channel_{{k}}:
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR1 ; SET LR6 LR5 ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR9 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR8 {{cr.in0}} LR15 ;;
    LD.MULT R0 LR5 {{cr.weights}} ;;
    MULT.RC.VE LR10 LR11 0 LR13 {{cr.mask}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR6 {{cr.weights}} ;;
    INC LR6 1 ;;
    MULT.RC.VE LR15 LR11 0 LR15 {{cr.mask}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT R0 LR6 {{cr.weights}} ;;
    MULT.RC.VE LR13 LR11 0 LR10 {{cr.mask}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR6 1 ;;
    {% if in0_d2 == 8 %}
    MULT.RC.VE LR13 LR11 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR12 {{cr.ds7}}.L ;;
    LD.MULT R0 LR6 {{cr.weights}} ;;
    MULT.RC.VE LR13 LR11 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR12 {{cr.ds8}}.L ;;
    {% endif %}
    INC LR8 1 ; INC LR11 1 ; INC LR7 1 ;;
    BLT.S LR11 LR9 no_wrap_{{k}} ;;
    SET LR11 CR0 ; INC LR5 4 ;;
no_wrap_{{k}}:
    BLT.S LR7 {{cr.cin}} channel_{{k}} ;;
    BEQ LR11 CR0 end_{{k}} ;;
    INC LR5 4 ; B end_{{k}} ;;
skip_{{k}}:
    ADD LR5 LR5 {{cr.skip}} ;;
end_{{k}}:
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR15 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR1 192 ; INC LR9 128 ; DEC LR10 1 ;;
    INC LR1 192 ; INC LR12 7 ; INC LR13 1 ;;
x:
    SET LR4 CR0 ; SET LR5 CR0 ;;
oc:
    LD.MULT R0 LR5 {{cr.weights}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR5 1 ;;
    {{column(0)}}
    {{column(1)}}
    {{column(2)}}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{cr.valid}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
    INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR4 {{cr.cout}} oc ;;
    ADD LR2 LR2 {{cr.cin}} ; INC LR0 1 ;;
    BLT.S LR0 {{cr.width}} x ;;
    HALT ;;
