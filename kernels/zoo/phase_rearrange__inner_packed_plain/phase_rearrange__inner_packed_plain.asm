    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR12 {{ cr.height }} ;;
y_loop:
    SET LR13 {{ cr.width }} ;;
x_loop:
{% for ph in range(kernel_height * kernel_width) %}
    SET LR2 LR1 ; SET LR3 LR8 ; SET LR4 {{ cr.out_channels }} ;;
{% for i in range(ph) %}
    ADD LR2 LR2 {{ cr.plane }} ;;
{% endfor %}
    SUB LR2 LR2 {{ cr.pitch }} ;;
    SET LR7 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ;;
    DEC LR7 1 ;;
gather_{{ ph }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR7 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR4 1 ; BNE LR4 CR1 gather_{{ ph }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR7 1 ; SET LR5 LR9 ;;
{% for i in range(ph // kernel_width) %}
    ADD LR5 LR5 {{ cr.out0_d3 }} ;;
{% endfor %}
{% for i in range(ph % kernel_width) %}
    INC LR5 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endfor %}
    INC LR8 1 ; INC LR9 {{ kernel_width }} ; DEC LR13 1 ;;
    BNE LR8 {{ cr.lanes }} no_wrap ;;
    SET LR8 CR0 ; INC LR1 1 ;;
no_wrap:
    BNE LR13 CR0 x_loop ;;
    ADD LR9 LR9 {{ cr.out0_d3 }} ; DEC LR12 1 ;;
    BNE LR12 CR0 y_loop ;;
    HALT ;;
