{# First draft: reproduce the cached prefix, one channel plane at a time. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% for h in range(in4_d1) %}
{% for copy in range(out0_d1 // in4_d1) %}
    SET LR1 CR0 ;;
{% for i in range(h) %}    ADD LR1 LR1 LR15 ;;
{% endfor %}
    LD.MULT.CYCLIC LR1 {{ cr.in4 }} LR0 ;;
    SET LR3 CR0 ;;
prefix_{{h}}_{{copy}}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in4 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR1 {{ cr.in4 }} LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR3 LR15 prefix_{{h}}_{{copy}} ;;
    {# Build the new final cache row from the head's interleaved values. #}
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
{% for i in range(h // 2) %}    INC LR3 1 ;;
{% endfor %}
    INC LR5 128 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR5 ; INC LR4 {{ (h % 2) * 64 + 129 }} ;;
    MULT.RC.VE LR4 CR1 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 on off LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR3 CR0 ;;
{% for i in range(h) %}    INC LR3 1 ;;
{% endfor %}
    LD.MULT.CYCLIC LR3 {{ cr.in2 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in3 }} LR0 ;;
{% for part in range(2) %}
{% if part %}    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{% endif %}
{% for j in range(in3_d3 // 8) %}
    SET LR4 LR8 ; SET LR5 LR9 ; SET LR6 LR10 ;;
    SET LR7 LR11 ; ADDBI LRD4 {{ j * 8 }} ;;
    ADDBI LRD6 {{ j * 16 + part }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_tail }}.L {% if part %}{{ cr.qf_out0 }}{% else %}{{ cr.qf_in3 }}{% endif %}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endfor %}
    HALT ;;
