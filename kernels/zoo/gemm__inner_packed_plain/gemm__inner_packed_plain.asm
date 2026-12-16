    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 CR0 ;;
batch:
    SET LR4 CR0 ; SET LR5 {{cr.s0_n}} ;;
feature:
    SET LR6 {{cr.pitch}} ; SET LR7 LR1 ; SET LR10 CR0 ;;
pixel:
    SET LR8 LR4 ; SET LR9 LR7 ;;
    LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
{% for chunk in range((s0_k + 127) // 128) %}
    LD.MULT R0 LR8 {{cr.w}} ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR12 {{ [0, ([128, s0_k - chunk * 128] | min) - 3] | max }} ; INC LR8 1 ; DEC LR11 1 ;;
{% if [128, s0_k - chunk * 128] | min == 2 %}    DEC LR12 1 ;;{% endif %}
{% if [128, s0_k - chunk * 128] | min > 1 %}
tap{{chunk}}:
    MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR11 1 ; ADD LR9 LR9 {{cr.pitch}} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ; BLT.S LR11 LR12 tap{{chunk}} ;;
{% endif %}
    MULT.RC.VE LR0 LR11 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR11 1{% if not loop.last %} ; ADD LR9 LR9 {{cr.pitch}} ; LD.MULT.CYCLIC LR9 {{cr.in0}} LR0{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR2 {{cr.in1}} LR0 ;;
    INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    INC LR10 1 ;;
    {% if (in0_d3 * 14) % 128 %}
    {% if (in0_d3 * 14 + 127) // 128 <= 255 %}
    SET LR11 CR0 ;;
    INC LR11 {{(in0_d3 * 14 + 127) // 128}} ;;
    BNE LR10 LR11 store_full ;;
    SET LR10 CR0 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; B store_done ;;
store_full:
    {% endif %}
    {% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;
store_done:
    INC LR3 1 ; INC LR7 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 pixel ;;
    SET LR4 LR8 ; DEC LR5 1 ;;
    BNE LR5 CR0 feature ;;
    SET LR1 LR9 ; DEC LR15 1 ;;
    INC LR1 1 ; BNE LR15 CR0 batch ;;
    HALT ;;
