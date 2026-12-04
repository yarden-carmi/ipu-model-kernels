{% for chunk in range((out0_d2 + 127) // 128) %}
    SET LR9 CR0 ;;
{% for i in range(0, [128, out0_d2 - chunk * 128] | min - 1, 255) %}    INC LR9 {{ [255, ([128, out0_d2 - chunk * 128] | min) - 1 - i] | min }} ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR14 127 ; LD.MULT.CYCLIC LR0 {{cr.onehot}} LR15 ;;
tc_{{chunk}}:
    SET LR4 CR0 ;;
tx_{{chunk}}:
{% for ky in range(3) %}
    MULT.RC.VE LR15 CR0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; SET LR5 CR0 ; SET LR6 LR4 ;;
{% if chunk %}    SET LR8 LR11 ;;
{% for i in range(7) %}    ADD LR8 LR8 LR8 ;;
{% endfor %}    ADD LR6 LR6 LR8 ;;
{% endif %}
{% if ky == 0 %}    SUB LR6 LR6 LR11 ;;{% elif ky == 2 %}    ADD LR6 LR6 LR11 ;;{% endif %}
ty_{{chunk}}_{{ky}}:
    SET LR7 LR5 ;;
{% if chunk %}    INC LR7 128 ;;{% endif %}
{% if ky == 0 %}    DEC LR7 1 ;;{% elif ky == 2 %}    INC LR7 1 ;;{% endif %}
    BLT.S LR7 CR0 ty_skip_{{chunk}}_{{ky}} ;;
    BGE.S LR7 {{cr.in0_d2}} ty_skip_{{chunk}}_{{ky}} ;;
    ADD LR8 LR6 LR1 ;;
    LD.MULT R0 LR8 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR5 {{cr.onehot}} LR15 ;;
    MULT.RC.VE LR15 LR3 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
ty_skip_{{chunk}}_{{ky}}:
    INC LR5 1 ; ADD LR6 LR6 LR12 ; BLT.S LR5 LR9 ty_{{chunk}}_{{ky}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full if chunk == 0 and out0_d2 > 128 else cr.height}}.L {{cr.qf_in0}}.L {{cr.transpose}} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
    INC LR4 1 ;;
    BLT.S LR4 {{cr.in0_d3}} tx_{{chunk}} ;;
    INC LR3 1 ; INC LR0 1 ;;
    BLT.S LR0 {{cr.in0_d1}} tc_{{chunk}} ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if chunk %}    INC LR2 {{chunk}} ;;{% endif %}
    SET LR14 CR0 ;;
{% for i in range(0, 20, 255) %}    INC LR14 {{ [255, 20 - i] | min }} ;;
{% endfor %}
co_{{chunk}}:
    SET LR3 CR0 ;;
ox_{{chunk}}:
    SET LR4 LR1 ;;
    LD.MULT.CYCLIC LR4 {{cr.weights}} LR15 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% for ky in range(3) %}{% for kx in range(3) %}
    SET LR5 LR3 ;;
{% if kx == 0 %}    DEC LR5 1 ;;{% elif kx == 2 %}    INC LR5 1 ;;{% endif %}
    BLT.S LR5 CR0 skip_{{chunk}}_{{ky}}_{{kx}} ;;
    BGE.S LR5 {{cr.in0_d3}} skip_{{chunk}}_{{ky}}_{{kx}} ;;
    ADD LR6 LR5 LR5 ;;
    ADD LR6 LR6 LR5 ;;
{% if ky %}    INC LR6 {{ky}} ;;
{% endif %}    SET LR7 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR4 {{cr.weights}} ;;
    INC LR4 1 ; INC LR5 128 ;;
    LD.MULT R1 LR4 {{cr.weights}} ;;
    INC LR4 1 ;;
ch_{{chunk}}_{{ky}}_{{kx}}:
    LD.MULT.CYCLIC LR6 {{cr.transpose}} LR15 ;;
    MULT.RC.VE LR15 LR7 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
    MULT.RC.VE LR15 LR5 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ADD LR6 LR6 LR13 ;;
    INC LR7 1 ; INC LR5 1 ; BLT.S LR7 LR10 ch_{{chunk}}_{{ky}}_{{kx}} ;;
    B end_{{chunk}}_{{ky}}_{{kx}} ;;
skip_{{chunk}}_{{ky}}_{{kx}}:
    INC LR4 2 ;;
end_{{chunk}}_{{ky}}_{{kx}}:
{% endfor %}{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0}} {{cr.full if chunk == 0 and out0_d2 > 128 else cr.height}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 {{ (out0_d2 + 127) // 128 }} ; INC LR3 1 ;;
    BLT.S LR3 {{cr.out0_d3}} ox_{{chunk}} ;;
    ADD LR4 LR1 LR14 ;;
    DEC LR4 1 ;;
    LD.MULT R0 LR4 {{cr.weights}} ;;
    ADD LR1 LR1 LR14 ; INC LR0 1 ;;
    BLT.S LR0 {{cr.out0_d1}} co_{{chunk}} ;;
{% endfor %}
    HALT ;;
