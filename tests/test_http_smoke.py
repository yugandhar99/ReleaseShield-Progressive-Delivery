"""Regression tests for the port-collision problem seen in WSL Ubuntu."""
import socket 

from scripts.http_smoke import choose_free_port


def test_port_selection_avoids_a_port_that_is_already_bound():
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as occupied:
        occupied.bind(("127.0.0.1", 0))
        taken_port = occupied.getsockname()[1]
        assert choose_free_port() != taken_port
